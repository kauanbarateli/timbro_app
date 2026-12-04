#!/usr/bin/env python3
"""Resume a saída do teste `RealLiveDiarization` com `TIMBRO_LIVEDIAR_SWEEP=1`.

  python3 docs/evidencias/33/resumir-calibracao.py <log> [--exigir faixa1,faixa2]

Para cada formato de janela e cada conjunto de regras de ligação, confere em todas as faixas
exigidas (padrão: todas menos as `*6vozes`) o critério do ticket: o mesmo número de grupos da faixa
inteira e no máximo 2 pontos a menos. Mostra os conjuntos que passam, os de maior folga primeiro, e
quantas faixas passam com as regras do app (limiar 0.7, mínimo 8, mesma 0.5).
"""
import re, sys

log = open(sys.argv[1], encoding="utf-8").read().splitlines()
whole = {}
varre = {}
for line in log:
    m = re.match(r"JANELAS (\S+) \| faixa inteira: (\d+) grupos \(\d+ com 1 s\) para (\d+) pessoas, ([\d.]+)%", line)
    if m:
        whole[m.group(1)] = (int(m.group(2)), float(m.group(4)))
    m = re.match(r"VARRE (\S+) (\S+) limiar=([\d.]+) minimo=([\d.]+) mesma=([\d.]+) grupos=(\d+) pessoas=(\d+) certo=([\d.]+)", line)
    if m:
        name, shape = m.group(1), m.group(2)
        rules = (float(m.group(3)), float(m.group(4)), float(m.group(5)))
        varre.setdefault((shape, rules), {})[name] = (int(m.group(6)), float(m.group(8)))

if "--exigir" in sys.argv:
    required = sys.argv[sys.argv.index("--exigir") + 1].split(",")
else:
    required = [n for n in whole if "6vozes" not in n]
shapes = sorted({s for s, _ in varre})
print("faixa inteira:", {n: "%d grupos, %.2f%%" % v for n, v in whole.items()})
print("faixas exigidas:", required)
for shape in shapes:
    rows = []
    for (s, rules), by in varre.items():
        if s != shape:
            continue
        margins = []
        passes = 0
        for name in required:
            if name not in by:
                continue
            groups, correct = by[name]
            margin = correct - (whole[name][1] - 2)
            ok = groups == whole[name][0] and margin >= 0
            passes += ok
            margins.append(correct - whole[name][1])
        rows.append((passes, min(margins), sum(margins) / len(margins), rules))
    rows.sort(reverse=True)
    full = [r for r in rows if r[0] == len(required)]
    print("\n== janelas %s: %d de %d conjuntos passam em todas" % (shape, len(full), len(rows)))
    for passes, worst, mean, rules in rows[:8]:
        print("  limiar=%.2f minimo=%.0f mesma=%.2f  passa %d/%d, pior %+.2f, media %+.2f" % (rules + (passes, len(required), worst, mean)))
    for passes, worst, mean, rules in rows:
        if rules == (0.7, 8.0, 0.5):
            print("  regras do app (0.70/8/0.50): passa %d/%d, pior %+.2f" % (passes, len(required), worst))
            for name, (groups, correct) in sorted(varre[(shape, rules)].items()):
                print("    %-22s %d grupos (inteira %d), %.2f%% (inteira %.2f%%)" % (name, groups, whole[name][0], correct, whole[name][1]))
