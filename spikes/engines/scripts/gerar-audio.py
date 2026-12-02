#!/usr/bin/env python3
"""Gera as faixas sintéticas da Prova A2 a partir do roteiro falado, com as vozes pt-BR do `say`.

Saída em <pasta> (padrão ~/TimbroProvas/A2/sintetico), fora do git:
  1voz.caf, 3vozes.caf, sobreposicao.caf (4 s, só as duas vozes juntas), longa.caf (1voz repetida 8 vezes, ~10 min, para fator de
  tempo real e memória) e 3vozes-sobreposicao.caf (a 3vozes com o turno 10, em que B e C falam juntos, no meio)
  e as versões *-ruido.caf (ruído de sala e corte de agudos)
  1voz.txt, 3vozes.txt        texto de referência (o roteiro)
  3vozes.verdade.json         quem fala e quando (referência da diarização)
  sobreposicao.verdade.json

A voz sintética é limpa e regular: é um piso otimista. A decisão final sai das gravações reais das calls.
Só biblioteca padrão do Python e as ferramentas do macOS (`say`, `afconvert`).
"""
import array, json, math, os, random, re, subprocess, sys, tempfile, wave

RATE = 16_000
AQUI = os.path.dirname(os.path.abspath(__file__))
ROTEIRO = json.load(open(os.path.join(AQUI, "..", "fixtures", "roteiro.json"), encoding="utf-8"))
SAIDA = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/TimbroProvas/A2/sintetico")
os.makedirs(SAIDA, exist_ok=True)
TMP = tempfile.mkdtemp(prefix="a2-")


def conferir_vozes():
    """Nomes soltos como `Eddy` e `Grandma` existem em vários idiomas e o `say` escolhe um deles, que não é o pt-BR.
    Por isso o roteiro guarda o nome completo, e aqui se confere que cada um está instalado como pt_BR."""
    lista = subprocess.run(["say", "-v", "?"], capture_output=True, text=True, check=True).stdout
    pt_br = {m.group(1) for m in (re.match(r"^(.*?)\s+pt_BR\s", l) for l in lista.splitlines()) if m}
    for pessoa, dados in ROTEIRO["falantes"].items():
        if dados["voz"] not in pt_br:
            sys.exit("voz %r (%s) não está instalada como pt_BR; vozes pt_BR: %s" % (dados["voz"], pessoa, sorted(pt_br)))


conferir_vozes()


def falar(texto, voz, nome):
    aiff = os.path.join(TMP, nome + ".aiff")
    wav = os.path.join(TMP, nome + ".wav")
    subprocess.run(["say", "-v", voz, "-o", aiff, texto], check=True)
    subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16@%d" % RATE, "-c", "1", aiff, wav], check=True)
    w = wave.open(wav, "rb")
    a = array.array("h")
    a.frombytes(w.readframes(w.getnframes()))
    return [x / 32768 for x in a]


def escrever_caf(amostras, caminho):
    wav = caminho[:-4] + ".tmp.wav"
    w = wave.open(wav, "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
    w.writeframes(array.array("h", [max(-32768, min(32767, int(round(v * 32767)))) for v in amostras]).tobytes())
    w.close()
    subprocess.run(["afconvert", "-f", "caff", "-d", "LEI16@%d" % RATE, "-c", "1", wav, caminho], check=True)
    os.remove(wav)


def pico_para(amostras, alvo=0.5):
    p = max(abs(v) for v in amostras) or 1
    return [v * alvo / p for v in amostras]


def ruido(amostras, snr_db=15, seed=11):
    """Ruído de sala (marrom, mais grave) a snr_db abaixo da fala, mais corte de agudos de um polo em ~6 kHz."""
    rnd = random.Random(seed)
    pot = sum(v * v for v in amostras) / len(amostras)
    n, acc = [], 0.0
    for _ in amostras:
        acc = 0.98 * acc + rnd.uniform(-1, 1)
        n.append(acc)
    pn = sum(v * v for v in n) / len(n)
    g = math.sqrt(pot / (10 ** (snr_db / 10)) / pn)
    saida = [v + g * r for v, r in zip(amostras, n)]
    a = math.exp(-2 * math.pi * 6000 / RATE)
    y, prev = [], 0.0
    for v in saida:
        prev = (1 - a) * v + a * prev
        y.append(prev)
    return pico_para(y)


turnos = ROTEIRO["turnos"]
voz_de = {p: d["voz"] for p, d in ROTEIRO["falantes"].items()}
rnd = random.Random(5)
audios = {t["n"]: falar(t["texto"], voz_de[t["pessoa"]], "t%d" % t["n"]) for t in turnos}
um_audio = {t["n"]: falar(t["texto"], voz_de["Você"], "u%d" % t["n"]) for t in turnos}


def montar(fonte, nome):
    faixa, verdade = [0.0] * int(0.5 * RATE), []
    for t in turnos:
        a = fonte[t["n"]]
        ini = len(faixa) / RATE
        faixa += a
        verdade.append({"turno": t["n"], "pessoa": t["pessoa"], "inicio": round(ini, 3), "fim": round(len(faixa) / RATE, 3)})
        faixa += [0.0] * int(rnd.uniform(0.35, 0.9) * RATE)
    faixa += [0.0] * int(0.5 * RATE)
    return pico_para(faixa), verdade


ref = " ".join(t["texto"] for t in turnos)
for nome, fonte in (("1voz", um_audio), ("3vozes", audios)):
    faixa, verdade = montar(fonte, nome)
    escrever_caf(faixa, os.path.join(SAIDA, nome + ".caf"))
    escrever_caf(ruido(faixa), os.path.join(SAIDA, nome + "-ruido.caf"))
    open(os.path.join(SAIDA, nome + ".txt"), "w", encoding="utf-8").write(ref + "\n")
    if nome == "3vozes":
        json.dump(verdade, open(os.path.join(SAIDA, "3vozes.verdade.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("%s: %.1f s" % (nome, len(faixa) / RATE))

# Faixa longa: a de uma voz repetida 8 vezes, para medir fator de tempo real e memória com mais de 10 min.
faixa1, _ = montar(um_audio, "longa")
escrever_caf(faixa1 * 8, os.path.join(SAIDA, "longa.caf"))
open(os.path.join(SAIDA, "longa.txt"), "w", encoding="utf-8").write(" ".join([ref] * 8) + "\n")
print("longa: %.1f s" % (len(faixa1) * 8 / RATE))

# Sobreposição (turno 10): B e C falam juntos por uns 3 s, cada um repetindo a frase anterior (turnos 8 e 9).
b = audios[8][: 3 * RATE]
c = audios[9][: 3 * RATE]
n = max(len(b), len(c))
mix = [0.0] * int(0.5 * RATE)
mix += [(b[i] if i < len(b) else 0.0) + (c[i] if i < len(c) else 0.0) for i in range(n)]
mix += [0.0] * int(0.5 * RATE)
escrever_caf(pico_para(mix), os.path.join(SAIDA, "sobreposicao.caf"))
json.dump([{"pessoa": "Teste B", "inicio": 0.5, "fim": round(0.5 + len(b) / RATE, 3)},
           {"pessoa": "Teste C", "inicio": 0.5, "fim": round(0.5 + len(c) / RATE, 3)}],
          open(os.path.join(SAIDA, "sobreposicao.verdade.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("sobreposicao: %.1f s" % (len(mix) / RATE))

# A 3vozes com o turno 10 no meio: B e C falam juntos por 3 s entre os turnos 9 e 11. Mostra se a sobreposição atrapalha o
# agrupamento dos turnos ao redor e o que a diarização faz quando duas pessoas falam ao mesmo tempo.
faixa, verdade = [0.0] * int(0.5 * RATE), []
for t in turnos:
    if t["n"] == 11:
        ini = len(faixa) / RATE
        faixa += mix[int(0.5 * RATE): int(0.5 * RATE) + n]
        fim = len(faixa) / RATE
        verdade += [{"turno": 10, "pessoa": "Teste B", "inicio": round(ini, 3), "fim": round(ini + len(b) / RATE, 3)},
                    {"turno": 10, "pessoa": "Teste C", "inicio": round(ini, 3), "fim": round(ini + len(c) / RATE, 3)}]
        faixa += [0.0] * int(rnd.uniform(0.35, 0.9) * RATE)
    a = audios[t["n"]]
    ini = len(faixa) / RATE
    faixa += a
    verdade.append({"turno": t["n"], "pessoa": t["pessoa"], "inicio": round(ini, 3), "fim": round(len(faixa) / RATE, 3)})
    faixa += [0.0] * int(rnd.uniform(0.35, 0.9) * RATE)
faixa += [0.0] * int(0.5 * RATE)
escrever_caf(pico_para(faixa), os.path.join(SAIDA, "3vozes-sobreposicao.caf"))
json.dump(verdade, open(os.path.join(SAIDA, "3vozes-sobreposicao.verdade.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("3vozes-sobreposicao: %.1f s" % (len(faixa) / RATE))
