#!/usr/bin/env python3
"""Monta as faixas remotas longas do ticket 33 em <saída> (padrão ~/TimbroProvas/33), fora do git.

Nada toca som: o `say` só escreve arquivo (`-o`). Só biblioteca padrão e as ferramentas do macOS.

  python3 docs/evidencias/33/gerar-faixas.py [saída]

Faixas (16 kHz, mono, Int16, como as da Prova A2), cada uma com a verdade `<nome>.verdade.json`:

  montada30   30 min com os turnos da 3vozes.caf cortados e sorteados (ganho, pausas, sobreposição e
              um ruído de sala que muda ao longo da reunião). "Uma faixa mais longa montada com elas".
  nova30      30 min com as três vozes da Prova A2 dizendo frases novas, sem repetir áudio; as
              proporções de fala são desiguais e a terceira pessoa só entra aos 8 min.
  nova6vozes  30 min com seis vozes, as três de antes e mais três vozes sintéticas parecidas entre si.
              Não é critério do ticket: mostra o que a ligação entre janelas aguenta.
"""
import array, json, math, os, random, subprocess, sys, tempfile, wave

RATE = 16_000
AQUI = os.path.dirname(os.path.abspath(__file__))
A2 = os.path.expanduser("~/TimbroProvas/A2/sintetico")
SAIDA = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/TimbroProvas/33")
os.makedirs(SAIDA, exist_ok=True)
TMP = tempfile.mkdtemp(prefix="t33-")

ROTEIRO = json.load(open(os.path.join(AQUI, "..", "..", "..", "spikes", "engines", "fixtures", "roteiro.json"), encoding="utf-8"))
VOZES = {p: d["voz"] for p, d in ROTEIRO["falantes"].items()}
EXTRAS = {
    "Teste D": "Reed (Português (Brasil))",
    "Teste E": "Shelley (Português (Brasil))",
    "Teste F": "Rocko (Português (Brasil))",
}


def ler(caminho):
    wav = os.path.join(TMP, "leitura.wav")
    subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16@%d" % RATE, "-c", "1", caminho, wav], check=True)
    with wave.open(wav, "rb") as w:
        a = array.array("h")
        a.frombytes(w.readframes(w.getnframes()))
    os.remove(wav)
    return a


def escrever(amostras, nome, verdade):
    wav = os.path.join(TMP, nome + ".wav")
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(amostras.tobytes())
    destino = os.path.join(SAIDA, nome + ".caf")
    subprocess.run(["afconvert", "-f", "caff", "-d", "LEI16@%d" % RATE, "-c", "1", wav, destino], check=True)
    os.remove(wav)
    with open(os.path.join(SAIDA, nome + ".verdade.json"), "w", encoding="utf-8") as f:
        json.dump(verdade, f, ensure_ascii=False, indent=1)
    falas = {}
    for t in verdade:
        falas[t["pessoa"]] = falas.get(t["pessoa"], 0) + t["fim"] - t["inicio"]
    print("%s: %.1f s, %d turnos, fala por pessoa: %s" % (
        nome, len(amostras) / RATE, len(verdade), {p: round(s) for p, s in sorted(falas.items())}))


def limitar(v):
    return max(-32768, min(32767, int(v)))


def somar(faixa, trecho, inicio, ganho):
    fim = inicio + len(trecho)
    if fim > len(faixa):
        faixa.extend([0] * (fim - len(faixa)))
    for i, v in enumerate(trecho):
        faixa[inicio + i] = limitar(faixa[inicio + i] + v * ganho)


def ruido_de_sala(faixa, semente):
    """Ruído marrom leve cujo nível muda a cada 5 minutos, como uma sala (ou um participante) mudando."""
    rnd = random.Random(semente)
    niveis = [0, 25, 70, 40, 110, 15, 55, 90]
    acc = 0.0
    bloco = 300 * RATE
    for i in range(len(faixa)):
        acc = 0.98 * acc + rnd.uniform(-1, 1)
        nivel = niveis[(i // bloco) % len(niveis)]
        if nivel:
            faixa[i] = limitar(faixa[i] + acc * nivel / 4)


def montar(escolher, minutos, semente, sobreposicao=0.04, ruido=True):
    """`escolher(t, anterior)` devolve (pessoa, amostras) para o turno que começa em `t` segundos."""
    rnd = random.Random(semente)
    faixa = array.array("h", [0] * int(0.5 * RATE))
    verdade = []
    anterior = None
    n = 0
    while len(faixa) < minutos * 60 * RATE:
        pessoa, trecho = escolher(len(faixa) / RATE, anterior, rnd)
        n += 1
        inicio = len(faixa)
        # De vez em quando a pessoa entra antes de a outra acabar.
        if verdade and pessoa != anterior and rnd.random() < sobreposicao:
            inicio = max(0, inicio - int(rnd.uniform(0.8, 1.8) * RATE))
        else:
            pausa = rnd.uniform(0.3, 1.1) if rnd.random() > 0.06 else rnd.uniform(2.5, 6.0)
            inicio += int(pausa * RATE)
        somar(faixa, trecho, inicio, rnd.uniform(0.55, 1.0))
        verdade.append({"turno": n, "pessoa": pessoa, "inicio": round(inicio / RATE, 3),
                        "fim": round((inicio + len(trecho)) / RATE, 3)})
        anterior = pessoa
    faixa.extend([0] * int(0.5 * RATE))
    if ruido:
        ruido_de_sala(faixa, semente + 1)
    return faixa, verdade


# montada30: os turnos da própria 3vozes.caf, cortados pela verdade.
base = ler(os.path.join(A2, "3vozes.caf"))
verdade_base = json.load(open(os.path.join(A2, "3vozes.verdade.json"), encoding="utf-8"))
turnos = {}
for t in verdade_base:
    turnos.setdefault(t["pessoa"], []).append(base[int(t["inicio"] * RATE): int(t["fim"] * RATE)])


def da_base(t, anterior, rnd):
    pessoa = rnd.choice([p for p in turnos if p != anterior] + ([anterior] if anterior and rnd.random() < 0.15 else []))
    return pessoa, rnd.choice(turnos[pessoa])


faixa, verdade = montar(da_base, 30, 33)
escrever(faixa, "montada30", verdade)

# Frases novas, sem repetir áudio.
SUJEITOS = ["a equipe de produto", "o time de design", "o cliente de São Paulo", "a extensão do navegador",
            "o modelo local", "o arquivo em Markdown", "a janela de revisão", "o ícone flutuante",
            "a pasta de reuniões", "o conector do Claude", "a transcrição ao vivo", "o relatório do mês",
            "o orçamento do trimestre", "a página de download", "o atalho do teclado", "a lista de participantes"]
VERBOS = ["precisa ser revisado", "ficou pronto ontem", "vai atrasar uma semana", "passou nos testes",
          "ainda tem um defeito", "já está aprovado", "depende de outra entrega", "mudou bastante",
          "pede mais uma rodada", "foi entregue hoje cedo", "continua em aberto", "vai para a próxima sprint"]
FINS = ["e eu queria ouvir a opinião de vocês.", "antes da reunião de sexta.", "se ninguém tiver objeção.",
        "porque o prazo está curto.", "como combinamos na semana passada.", "e depois a gente fecha o resto.",
        "com o que temos hoje.", "mesmo que custe um pouco mais.", "para não repetir o problema de maio.",
        "e eu mando o resumo por escrito."]
CURTAS = ["Sim.", "Concordo.", "Certo.", "Pode ser.", "Isso mesmo.", "Não sei não.", "Fechado.", "Entendi."]
ABERTURAS = ["", "Então, ", "Olha, ", "Só um detalhe: ", "Voltando ao ponto, ", "Do meu lado, ", "Na minha opinião, "]


def frase(rnd):
    s = "%s %s %s %s" % (rnd.choice(ABERTURAS), rnd.choice(SUJEITOS), rnd.choice(VERBOS), rnd.choice(FINS))
    s = s.strip()
    return s[0].upper() + s[1:]


def falar(texto, voz):
    aiff = os.path.join(TMP, "fala.aiff")
    subprocess.run(["say", "-v", voz, "-o", aiff, texto], check=True)
    a = ler(aiff)
    os.remove(aiff)
    pico = max(1, max(abs(v) for v in a))
    return array.array("h", [limitar(v * 16000 / pico) for v in a])


def turno_novo(rnd, voz):
    sorte = rnd.random()
    if sorte < 0.12:
        return falar(rnd.choice(CURTAS), voz)
    quantas = 1 if sorte < 0.55 else (2 if sorte < 0.85 else rnd.randint(3, 4))
    return falar(" ".join(frase(rnd) for _ in range(quantas)), voz)


def vozes_novas(t, anterior, rnd):
    # A primeira pessoa fala mais, e a terceira só entra aos 8 minutos.
    pesos = {"Você": 5, "Teste B": 3, "Teste C": 2 if t > 480 else 0}
    opcoes = [p for p, w in pesos.items() if w and p != anterior]
    pessoa = rnd.choices(opcoes, weights=[pesos[p] for p in opcoes])[0]
    return pessoa, turno_novo(rnd, VOZES[pessoa])


faixa, verdade = montar(vozes_novas, 30, 71)
escrever(faixa, "nova30", verdade)

SEIS = dict(VOZES, **EXTRAS)


def seis_vozes(t, anterior, rnd):
    pessoa = rnd.choice([p for p in SEIS if p != anterior])
    return pessoa, turno_novo(rnd, SEIS[pessoa])


faixa, verdade = montar(seis_vozes, 30, 97)
escrever(faixa, "nova6vozes", verdade)
os.rmdir(TMP)
