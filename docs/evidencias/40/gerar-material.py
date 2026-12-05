#!/usr/bin/env python3
"""Gera o material sintético das medidas dos tickets 40, 39 e 41 em <saída> (padrão
~/TimbroProvas/39), fora do git. Tudo é inventado: não há reunião, pessoa nem projeto real.

  python3 docs/evidencias/40/gerar-material.py [saída]

Nada toca som: o `say` só escreve arquivo (`-o`). Só biblioteca padrão e as ferramentas do macOS.
Lê as faixas da Prova A2 (`~/TimbroProvas/A2/sintetico`), que o `spikes/engines/scripts/gerar-audio.py`
gera. Cada faixa sai em 16 kHz, mono, Int16, com o texto de referência (`.txt`) e a verdade dos
turnos (`.verdade.json`, quando tem fala).

Pastas:
  filtro/   limpo (1voz, 3vozes, nova-uma, nova-tres) e degradado (-baixa, -zumbido, -ruido45, -pior)
  corte/    faixas de microfone de reunião, caladas, mudas, com uma frase e com pausas
  eco/      sem fones: a faixa remota vazando no microfone (conjuntos `r` e `n`)
"""
import array, json, math, operator, os, random, subprocess, sys, tempfile, wave
from itertools import repeat

RATE = 16_000
AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.abspath(os.path.join(AQUI, "..", "..", ".."))
A2 = os.path.expanduser("~/TimbroProvas/A2/sintetico")
SAIDA = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/TimbroProvas/39")
TMP = tempfile.mkdtemp(prefix="t40-")
ROTEIRO = json.load(open(os.path.join(RAIZ, "spikes", "engines", "fixtures", "roteiro.json"), encoding="utf-8"))
TEXTO_DO_TURNO = {t["n"]: t["texto"] for t in ROTEIRO["turnos"]}

# Frases novas, com outras vozes pt-BR do `say`.
NOVA_UMA = [
    "Bom dia, vou resumir a semana antes de abrir para perguntas.",
    "O relatório de suporte chegou na segunda e mostra menos chamados do que em outubro.",
    "A maior parte das dúvidas ainda é sobre como trocar o microfone no meio da conversa.",
    "Na quarta, revisamos a página de download e tiramos duas frases que confundiam.",
    "O próximo passo é medir quanto tempo a pessoa espera depois de encerrar a gravação.",
    "Se passar de um minuto numa reunião longa, a gente precisa olhar a separação das vozes.",
    "Também quero conferir se o arquivo abre bem no celular e no computador antigo.",
    "A lista de nomes preferidos ajudou bastante com os sobrenomes difíceis.",
    "Deixo anotado que o prazo combinado é sexta-feira, no fim da tarde.",
    "Alguém quer acrescentar alguma coisa antes de fecharmos?",
]
NOVA_TRES = [
    ("X", "Vamos revisar o cronograma da próxima entrega antes que a semana acabe."),
    ("Y", "O desenho das telas está pronto, falta só a aprovação do texto."),
    ("Z", "Eu consigo testar no computador antigo amanhã de manhã."),
    ("X", "Ótimo. E a documentação, quem fecha?"),
    ("Y", "Eu fecho a parte de instalação até quinta."),
    ("Z", "Perfeito."),
    ("X", "Precisamos avisar quem baixa pela página que a permissão volta a cada versão."),
    ("Y", "Isso já está escrito, mas posso colocar mais perto do botão."),
    ("Z", "Também vale mostrar quanto espaço o modelo ocupa no disco."),
    ("X", "Concordo, e sem prometer o que a gente ainda não mediu."),
    ("Y", "Combinado."),
    ("Z", "Então fechamos por hoje e conversamos de novo na segunda."),
]
VOZES = {
    "uma": "Flo (Português (Brasil))",
    "X": "Reed (Português (Brasil))",
    "Y": "Shelley (Português (Brasil))",
    "Z": "Rocko (Português (Brasil))",
}


# --- Entrada e saída ---------------------------------------------------------------------------

def ler(caminho):
    wav = os.path.join(TMP, "leitura.wav")
    subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16@%d" % RATE, "-c", "1", caminho, wav], check=True)
    with wave.open(wav, "rb") as w:
        a = array.array("h")
        a.frombytes(w.readframes(w.getnframes()))
    os.remove(wav)
    return array.array("d", map(operator.truediv, a, repeat(32768.0)))


def escrever(amostras, caminho, texto=None, verdade=None):
    os.makedirs(os.path.dirname(caminho), exist_ok=True)
    wav = caminho + ".tmp.wav"
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(array.array("h", (max(-32768, min(32767, int(round(v * 32767)))) for v in amostras)).tobytes())
    subprocess.run(["afconvert", "-f", "caff", "-d", "LEI16@%d" % RATE, "-c", "1", wav, caminho + ".caf"], check=True)
    os.remove(wav)
    if texto is not None:
        with open(caminho + ".txt", "w", encoding="utf-8") as f:
            f.write(texto + "\n")
    if verdade is not None:
        with open(caminho + ".verdade.json", "w", encoding="utf-8") as f:
            json.dump(verdade, f, ensure_ascii=False, indent=1)


def falar(texto, voz, nome):
    aiff = os.path.join(TMP, nome + ".aiff")
    subprocess.run(["say", "-v", voz, "-o", aiff, texto], check=True)
    a = ler(aiff)
    os.remove(aiff)
    return a


# --- Níveis ------------------------------------------------------------------------------------

def db(potencia):
    return 10 * math.log10(potencia) if potencia > 0 else -200.0


def nivel_de_fala(x):
    """Média de potência dos quadros de 20 ms pelo menos 6 dB acima do piso (percentil 10) e de
    −60 dBFS: a régua do nivelamento."""
    n = RATE // 50
    quadros = [sum(map(operator.mul, x[i:i + n], x[i:i + n])) / n for i in range(0, len(x) - n + 1, n)]
    audiveis = sorted(q for q in quadros if db(q) > -96)
    if not audiveis:
        return -200.0
    piso = db(audiveis[len(audiveis) // 10])
    fala = [q for q in audiveis if db(q) >= max(piso + 6, -60)]
    return db(sum(fala) / len(fala)) if fala else -200.0


def vezes(x, g):
    return array.array("d", map(operator.mul, x, repeat(g)))


def somar(a, b):
    return array.array("d", map(operator.add, a, b))


def para_nivel(x, alvo):
    return vezes(x, 10 ** ((alvo - nivel_de_fala(x)) / 20))


def pico(x, alvo=0.5):
    p = max(map(abs, x)) or 1.0
    return vezes(x, alvo / p)


def ruido(n, nivel, semente):
    """Ruído rosa (filtro de Paul Kellet) com RMS `nivel` dBFS."""
    rnd = random.Random(semente)
    b0 = b1 = b2 = 0.0
    saida = array.array("d", repeat(0.0, n))
    for i in range(n):
        w = rnd.uniform(-1, 1)
        b0 = 0.99765 * b0 + w * 0.0990460
        b1 = 0.96300 * b1 + w * 0.2965164
        b2 = 0.57000 * b2 + w * 1.0526913
        saida[i] = b0 + b1 + b2 + w * 0.1848
    rms = math.sqrt(sum(map(operator.mul, saida, saida)) / max(n, 1))
    return vezes(saida, 10 ** (nivel / 20) / rms)


def zumbido(n, n60=-32.0, n120=-40.0, n180=-46.0):
    partes = [(60.0, n60), (120.0, n120), (180.0, n180)]
    saida = array.array("d", repeat(0.0, n))
    for f, nivel in partes:
        a = 10 ** (nivel / 20) * math.sqrt(2)
        w = 2 * math.pi * f / RATE
        saida = somar(saida, array.array("d", (a * math.sin(w * i) for i in range(n))))
    return saida


def silencio(n):
    return array.array("d", repeat(0.0, int(n)))


def colocar(faixa, trecho, inicio):
    """Soma `trecho` em `faixa` a partir do quadro `inicio`, crescendo se preciso."""
    fim = inicio + len(trecho)
    if fim > len(faixa):
        faixa.extend(repeat(0.0, fim - len(faixa)))
    faixa[inicio:fim] = somar(faixa[inicio:fim], trecho)
    return fim


# --- Faixas base -------------------------------------------------------------------------------

def base_a2(nome):
    return ler(os.path.join(A2, nome + ".caf"))


VERDADE_3VOZES = json.load(open(os.path.join(A2, "3vozes.verdade.json"), encoding="utf-8"))
TRES = base_a2("3vozes")
TURNOS_3VOZES = [
    (t["pessoa"], TRES[int(t["inicio"] * RATE): int(t["fim"] * RATE)], t["inicio"], TEXTO_DO_TURNO[t["turno"]])
    for t in VERDADE_3VOZES
]


def montar_nova_tres():
    rnd = random.Random(40)
    faixa = silencio(0.6 * RATE)
    verdade, turnos = [], []
    for n, (quem, texto) in enumerate(NOVA_TRES, 1):
        a = falar(texto, VOZES[quem], "nova%d" % n)
        inicio = len(faixa) / RATE
        faixa.extend(a)
        verdade.append({"turno": n, "pessoa": quem, "inicio": round(inicio, 3), "fim": round(len(faixa) / RATE, 3)})
        turnos.append((quem, a, inicio, texto))
        faixa.extend(silencio(rnd.uniform(0.4, 0.9) * RATE))
    faixa.extend(silencio(0.5 * RATE))
    return pico(faixa), verdade, turnos


def montar_nova_uma():
    rnd = random.Random(41)
    faixa = silencio(0.5 * RATE)
    verdade = []
    for n, texto in enumerate(NOVA_UMA, 1):
        a = falar(texto, VOZES["uma"], "uma%d" % n)
        inicio = len(faixa) / RATE
        faixa.extend(a)
        verdade.append({"turno": n, "pessoa": "uma", "inicio": round(inicio, 3), "fim": round(len(faixa) / RATE, 3)})
        faixa.extend(silencio(rnd.uniform(0.4, 1.2) * RATE))
    faixa.extend(silencio(0.5 * RATE))
    return pico(faixa), verdade


def gerar_filtro():
    pasta = os.path.join(SAIDA, "filtro")
    nova_tres, vt, turnos_nova = montar_nova_tres()
    nova_uma, vu = montar_nova_uma()
    ref_tres = " ".join(t for _, t in NOVA_TRES)
    ref_uma = " ".join(NOVA_UMA)
    ref_a2 = open(os.path.join(A2, "3vozes.txt"), encoding="utf-8").read().strip()
    bases = {
        "1voz": (base_a2("1voz"), ref_a2, None),
        "3vozes": (TRES, ref_a2, VERDADE_3VOZES),
        "nova-uma": (nova_uma, ref_uma, vu),
        "nova-tres": (nova_tres, ref_tres, vt),
    }
    for semente, (nome, (x, ref, verdade)) in enumerate(bases.items(), 100):
        n = len(x)
        # O limpo sai como veio, com um piso de ruído de microfone silencioso.
        escrever(somar(x, ruido(n, -72, semente)), os.path.join(pasta, nome), ref, verdade)
        baixa = para_nivel(x, -35)
        escrever(somar(baixa, ruido(n, -70, semente)), os.path.join(pasta, nome + "-baixa"), ref, verdade)
        escrever(somar(somar(x, zumbido(n)), ruido(n, -72, semente)), os.path.join(pasta, nome + "-zumbido"), ref, verdade)
        escrever(somar(x, ruido(n, -45, semente)), os.path.join(pasta, nome + "-ruido45"), ref, verdade)
        pior = somar(somar(baixa, zumbido(n, -38, -46, -52)), ruido(n, -50, semente))
        escrever(pior, os.path.join(pasta, nome + "-pior"), ref, verdade)
        print("filtro/%s: %.1f s, fala %.1f dBFS" % (nome, n / RATE, nivel_de_fala(x)))
    return turnos_nova


def gerar_corte():
    pasta = os.path.join(SAIDA, "corte")
    seus = [(i, t) for i, t in enumerate(TURNOS_3VOZES) if t[0] == "Você"]
    duracao = len(TRES) / RATE
    # O microfone de uma reunião: só os turnos de quem usa o Mac, três voltas, com 90 s entre elas.
    faixa = silencio(0)
    verdade, textos, n = [], [], 0
    for volta in range(3):
        base = volta * (duracao + 90)
        for _, (quem, trecho, inicio, texto) in seus:
            n += 1
            fim = colocar(faixa, trecho, int((base + inicio) * RATE))
            verdade.append({"turno": n, "pessoa": quem, "inicio": round(base + inicio, 3), "fim": round(fim / RATE, 3)})
            textos.append(texto)
    faixa.extend(silencio((3 * (duracao + 90) + 30) * RATE - len(faixa)))
    ref = " ".join(textos)
    escrever(somar(faixa, ruido(len(faixa), -62, 7)), os.path.join(pasta, "mic-reuniao"), ref, verdade)
    escrever(somar(faixa, ruido(len(faixa), -45, 8)), os.path.join(pasta, "mic-reuniao-ruido"), ref, verdade)
    baixa = para_nivel(faixa, -35)
    escrever(somar(baixa, ruido(len(faixa), -68, 9)), os.path.join(pasta, "mic-reuniao-baixa"), ref, verdade)
    print("corte/mic-reuniao: %.1f s" % (len(faixa) / RATE))

    # Calado por minutos (sala) e mudo (zeros).
    calado = ruido(int(300 * RATE), -55, 10)
    escrever(calado, os.path.join(pasta, "mic-calado"), "", [])
    escrever(silencio(180 * RATE), os.path.join(pasta, "mic-mudo"), "", [])

    # Uma frase só no meio de seis minutos.
    frase = "Sim, concordo com o prazo e entrego na sexta."
    a = pico(falar(frase, "Luciana (Português (Brasil))", "frase"))
    faixa = silencio(360 * RATE)
    fim = colocar(faixa, a, int(180 * RATE))
    escrever(somar(faixa, ruido(len(faixa), -55, 11)), os.path.join(pasta, "mic-uma-frase"), frase,
             [{"turno": 1, "pessoa": "Você", "inicio": 180.0, "fim": round(fim / RATE, 3)}])

    # Os turnos da 3vozes com pausas longas entre eles.
    rnd = random.Random(12)
    faixa = silencio(2 * RATE)
    verdade, textos = [], []
    for n, (quem, trecho, _, texto) in enumerate(TURNOS_3VOZES, 1):
        inicio = len(faixa) / RATE
        faixa.extend(trecho)
        verdade.append({"turno": n, "pessoa": quem, "inicio": round(inicio, 3), "fim": round(len(faixa) / RATE, 3)})
        textos.append(texto)
        faixa.extend(silencio(rnd.uniform(1.5, 8.0) * RATE))
    escrever(somar(faixa, ruido(len(faixa), -65, 13)), os.path.join(pasta, "pausas"), " ".join(textos), verdade)
    print("corte/pausas: %.1f s" % (len(faixa) / RATE))


# --- Eco ----------------------------------------------------------------------------------------

def passa(x, corte, alto):
    """Um polo: o alto-falante pequeno não toca grave nem agudo demais."""
    a = math.exp(-2 * math.pi * corte / RATE)
    y = array.array("d", repeat(0.0, len(x)))
    s = 0.0
    for i, v in enumerate(x):
        s = (1 - a) * v + a * s
        y[i] = v - s if alto else s
    return y


def sala(x, semente):
    """Resposta de sala sintética sem o atraso direto: o caminho direto e reflexões esparsas com
    decaimento exponencial (RT60 de uns 0,35 s)."""
    rnd = random.Random(semente)
    derivas = [(0, 1.0)]
    for _ in range(90):
        t = rnd.expovariate(1 / 0.045)
        if t > 0.35:
            continue
        derivas.append((int(t * RATE) + 20, rnd.choice([-1, 1]) * rnd.uniform(0.15, 0.6) * 10 ** (-3 * t / 0.35)))
    y = array.array("d", repeat(0.0, len(x)))
    for atraso, g in derivas:
        if atraso >= len(x):
            continue
        y[atraso:] = array.array("d", map(operator.add, y[atraso:], map(operator.mul, x[:len(x) - atraso], repeat(g))))
    return passa(passa(y, 150, True), 6000, False)


def vazamento(remota, reverberada, atraso_ms, nivel_db):
    """O que o microfone ouve do alto-falante: `reverberada`, `atraso_ms` depois, `nivel_db` abaixo
    da fala remota."""
    d = int(atraso_ms * RATE / 1000)
    y = silencio(len(remota))
    y[d:] = reverberada[:len(remota) - d]
    return vezes(y, 10 ** ((nivel_de_fala(remota) + nivel_db - nivel_de_fala(y)) / 20))


def conjunto_de_eco(nome, turnos, proprio, semente):
    """`turnos` são (quem, amostras, início, texto) de uma reunião; `proprio` é quem usa o Mac."""
    pasta = os.path.join(SAIDA, "eco")
    duracao = max(inicio + len(a) / RATE for _, a, inicio, _ in turnos) + 1.0
    remota = silencio(duracao * RATE)
    verdade_remota, textos_remotos = [], []
    meus, remotos = [], []
    for quem, a, inicio, texto in turnos:
        (meus if quem == proprio else remotos).append((quem, a, inicio, texto))
    for n, (quem, a, inicio, texto) in enumerate(remotos, 1):
        fim = colocar(remota, a, int(inicio * RATE))
        verdade_remota.append({"turno": n, "pessoa": quem, "inicio": round(inicio, 3), "fim": round(fim / RATE, 3)})
        textos_remotos.append(texto)
    remota = remota[:int(duracao * RATE)]
    escrever(remota, os.path.join(pasta, nome + "-remota"), " ".join(textos_remotos), verdade_remota)
    reverberada = sala(remota, semente)

    def faixa_propria(sobreposta):
        y = silencio(len(remota))
        verdade, textos = [], []
        if sobreposta:
            # Cada fala própria começa 0,6 s depois de uma fala remota longa, por cima dela.
            alvos = sorted(remotos, key=lambda t: -len(t[1]))[:len(meus)]
            alvos = sorted(alvos, key=lambda t: t[2])
            inicios = [t[2] + 0.6 for t in alvos]
        else:
            inicios = [t[2] for t in meus]
        ocupado = 0.0
        for n, ((quem, a, _, texto), inicio) in enumerate(zip(meus, inicios), 1):
            inicio = max(inicio, ocupado + 0.3)
            if int(inicio * RATE) + len(a) > len(y):
                continue
            fim = colocar(y, a, int(inicio * RATE))
            ocupado = fim / RATE
            verdade.append({"turno": n, "pessoa": quem, "inicio": round(inicio, 3), "fim": round(fim / RATE, 3)})
            textos.append(texto)
        return y[:len(remota)], verdade, " ".join(textos)

    alternada = faixa_propria(False)
    sobreposta = faixa_propria(True)
    chao = ruido(len(remota), -65, semente + 1)
    casos = [("so-d45", None, 45, -15)]
    casos += [("alt-d%d" % d, alternada, d, -15) for d in (30, 45, 60)]
    casos += [("sob-d%d" % d, sobreposta, d, -15) for d in (30, 45, 60, 120, 250)]
    casos += [("sob-d45-g6", sobreposta, 45, -6)]
    casos += [("fones-alt", alternada, None, None), ("fones-sob", sobreposta, None, None)]
    for caso, propria, atraso, nivel in casos:
        y, verdade, texto = propria if propria else (silencio(len(remota)), [], "")
        mic = somar(y, chao)
        if atraso is not None:
            mic = somar(mic, vazamento(remota, reverberada, atraso, nivel))
        escrever(mic, os.path.join(pasta, "%s-%s" % (nome, caso)), texto, verdade)
    print("eco/%s: %.1f s, %d falas remotas, %d próprias" % (nome, duracao, len(remotos), len(meus)))


def main():
    os.makedirs(SAIDA, exist_ok=True)
    turnos_nova = gerar_filtro()
    gerar_corte()
    conjunto_de_eco("r", TURNOS_3VOZES, "Você", 21)
    conjunto_de_eco("n", turnos_nova, "X", 22)
    print("pronto em", SAIDA)


main()
