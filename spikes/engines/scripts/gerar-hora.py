#!/usr/bin/env python3
"""Monta `hora.caf` (~60 min) repetindo a faixa longa da Prova A2, para medir tempo e memória com uma call inteira.
Lê ~/TimbroProvas/A2/sintetico/longa.caf e grava hora.caf e hora.txt ao lado. Só biblioteca padrão e `afconvert`.
Repete só os bytes de PCM (sem lista de floats), então usa pouca memória."""
import os, subprocess, tempfile, wave

PASTA = os.path.expanduser("~/TimbroProvas/A2/sintetico")
REPETICOES = 6  # 6 × 625 s = 62,5 min
tmp = tempfile.mkdtemp(prefix="a2-hora-")
wav_in = os.path.join(tmp, "longa.wav")
wav_out = os.path.join(tmp, "hora.wav")
subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16@16000", "-c", "1", os.path.join(PASTA, "longa.caf"), wav_in], check=True)
with wave.open(wav_in, "rb") as w:
    params, pcm = w.getparams(), w.readframes(w.getnframes())
with wave.open(wav_out, "wb") as o:
    o.setparams(params)
    for _ in range(REPETICOES):
        o.writeframes(pcm)
subprocess.run(["afconvert", "-f", "caff", "-d", "LEI16@16000", "-c", "1", wav_out, os.path.join(PASTA, "hora.caf")], check=True)
texto = open(os.path.join(PASTA, "longa.txt"), encoding="utf-8").read().strip()
open(os.path.join(PASTA, "hora.txt"), "w", encoding="utf-8").write(" ".join([texto] * REPETICOES) + "\n")
os.remove(wav_in); os.remove(wav_out); os.rmdir(tmp)
print("hora: %.1f s" % (len(pcm) / 2 / 16000 * REPETICOES))
