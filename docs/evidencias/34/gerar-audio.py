#!/usr/bin/env python3
"""Gera em <saída> duas faixas sintéticas curtas para o `verificar-real.sh` do ticket 34:
`microphone.caf` (uma voz) e `meeting.caf` (duas vozes se revezando), com os textos ao lado.

Nada toca som: o `say` só escreve arquivo (`-o`). As frases são inventadas. Só biblioteca padrão e
as ferramentas do macOS.

  python3 docs/evidencias/34/gerar-audio.py <saída>
"""
import array, os, subprocess, sys, tempfile, wave

RATE = 16_000
VOZ = {
    "Você": "Luciana (Português (Brasil))",
    "B": "Eddy (Português (Brasil))",
    "C": "Grandma (Português (Brasil))",
}
MICROFONE = [
    ("Você", "Bom dia, pessoal. Hoje vamos revisar o protótipo do Timbro."),
    ("Você", "A ideia é gravar a reunião e salvar tudo em Markdown no Mac."),
    ("Você", "Marina Albuquerque vai cuidar do orçamento de dezembro."),
    ("Você", "Obrigado, até a próxima semana."),
]
REUNIAO = [
    ("B", "Bom dia! Pode falar, estamos ouvindo."),
    ("C", "Eu preciso dos dados de novembro antes de sexta."),
    ("B", "Posso mandar tudo amanhã de manhã, junto com o relatório."),
    ("C", "Ótimo, então fechamos a pauta por hoje."),
    ("B", "Combinado, falamos na quinta."),
]


def sintetizar(pasta, nome, falas, pausa):
    faixa = array.array("h", [0] * RATE)
    for numero, (pessoa, texto) in enumerate(falas):
        aiff = os.path.join(pasta, "%s-%d.aiff" % (nome, numero))
        wav = aiff[:-5] + ".wav"
        subprocess.run(["say", "-v", VOZ[pessoa], "-o", aiff, texto], check=True)
        subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16@%d" % RATE, "-c", "1", aiff, wav], check=True)
        with wave.open(wav, "rb") as w:
            trecho = array.array("h")
            trecho.frombytes(w.readframes(w.getnframes()))
        faixa.extend(trecho)
        faixa.extend([0] * int(pausa * RATE))
    return faixa


def escrever(pasta, saida, nome, faixa, falas):
    wav = os.path.join(pasta, nome + ".wav")
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(faixa.tobytes())
    subprocess.run(
        ["afconvert", "-f", "caff", "-d", "LEI16@%d" % RATE, "-c", "1", wav,
         os.path.join(saida, nome + ".caf")], check=True)
    with open(os.path.join(saida, nome + ".txt"), "w", encoding="utf-8") as f:
        f.write("\n".join("%s: %s" % fala for fala in falas) + "\n")
    print("%s.caf: %.1f s" % (nome, len(faixa) / RATE))


if len(sys.argv) != 2:
    sys.exit("uso: gerar-audio.py <saída>")
saida = os.path.expanduser(sys.argv[1])
os.makedirs(saida, exist_ok=True)
with tempfile.TemporaryDirectory(prefix="t34-") as pasta:
    escrever(pasta, saida, "microphone", sintetizar(pasta, "mic", MICROFONE, 0.9), MICROFONE)
    escrever(pasta, saida, "meeting", sintetizar(pasta, "reuniao", REUNIAO, 0.6), REUNIAO)
