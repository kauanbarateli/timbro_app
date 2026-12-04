#!/usr/bin/env python3
"""Gera as faixas sintéticas com nomes e termos da prova de vocabulário do ticket 31.

Tudo é inventado: não há reunião, pessoa nem projeto real. Saída em <pasta> (padrão
~/TimbroProvas/31/termos), fora do git:
  termos-a.caf, termos-a-ruido.caf   vozes Luciana, Eddy e Grandma
  termos-b.caf, termos-b-ruido.caf   vozes Reed, Flo e Sandy
  termos.txt                         texto de referência (o mesmo nas quatro)

O `say` só grava em arquivo (`-o`): nada toca no alto-falante.
Só biblioteca padrão do Python e as ferramentas do macOS (`say`, `afconvert`).
"""
import array, math, os, random, subprocess, sys, tempfile, wave

RATE = 16_000
SAIDA = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/TimbroProvas/31/termos")
os.makedirs(SAIDA, exist_ok=True)
TMP = tempfile.mkdtemp(prefix="t31-")

VOZES = {
    "a": {"V": "Luciana (Português (Brasil))", "B": "Eddy (Português (Brasil))", "C": "Grandma (Português (Brasil))"},
    "b": {"V": "Reed (Português (Brasil))", "B": "Flo (Português (Brasil))", "C": "Sandy (Português (Brasil))"},
}

TURNOS = [
    ("V", "Bom dia. Hoje a pauta é o projeto Araponga e a migração do banco para o Supabase."),
    ("B", "A Thaís Vasconcellos já terminou o painel no Grafana, mas falta o alerta de memória."),
    ("C", "O cluster de Kubernetes ficou instável na sexta, e o Rennan Queiroga passou o fim de semana olhando os registros."),
    ("V", "Eu quero publicar a página nova na Vercel antes de quarta-feira."),
    ("B", "O Ubiratã perguntou se o projeto Quixaba entra neste ciclo ou fica para o próximo."),
    ("C", "Fica para o próximo. Primeiro fechamos o Araponga, depois o Quixaba."),
    ("V", "A separação das vozes usa o FluidAudio, e o Xavier Brotas cuida dos testes."),
    ("B", "A Yasmin mandou o relatório de suporte e pediu para revisar os prazos com calma."),
    ("C", "Combinado. Eu falo com a Thaís e com o Rennan depois do almoço."),
    ("V", "Se o Supabase não aguentar a carga, voltamos para o plano antigo sem perder os dados."),
    ("B", "Concordo. O Grafana mostra a demora por região, então dá para decidir com números."),
    ("C", "Então fechado. Até quarta."),
]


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
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(RATE)
    w.writeframes(array.array("h", [max(-32768, min(32767, int(round(v * 32767)))) for v in amostras]).tobytes())
    w.close()
    subprocess.run(["afconvert", "-f", "caff", "-d", "LEI16@%d" % RATE, "-c", "1", wav, caminho], check=True)
    os.remove(wav)


def pico_para(amostras, alvo=0.5):
    p = max(abs(v) for v in amostras) or 1
    return [v * alvo / p for v in amostras]


def ruido(amostras, snr_db=15, seed=11):
    """O mesmo ruído da prova A2: marrom a snr_db abaixo da fala, mais corte de agudos em ~6 kHz."""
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


for conjunto, vozes in VOZES.items():
    rnd = random.Random(5 if conjunto == "a" else 7)
    faixa = [0.0] * int(0.5 * RATE)
    for i, (quem, texto) in enumerate(TURNOS):
        faixa += falar(texto, vozes[quem], "%s%d" % (conjunto, i))
        faixa += [0.0] * int(rnd.uniform(0.35, 0.9) * RATE)
    faixa += [0.0] * int(0.5 * RATE)
    faixa = pico_para(faixa)
    escrever_caf(faixa, os.path.join(SAIDA, "termos-%s.caf" % conjunto))
    escrever_caf(ruido(faixa), os.path.join(SAIDA, "termos-%s-ruido.caf" % conjunto))
    print("termos-%s: %.1f s" % (conjunto, len(faixa) / RATE))

open(os.path.join(SAIDA, "termos.txt"), "w", encoding="utf-8").write(" ".join(t for _, t in TURNOS) + "\n")
