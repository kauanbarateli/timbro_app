#!/usr/bin/env python3
"""Resume as medidas do ticket 32 (medidas/etapas-*.txt e espera-*.txt) em tabelas Markdown.

Cada rodada é um par: Debug e, logo depois, Release. De cada medida saem a mediana de cada lado, o
menor e o maior valor, e a mediana das razões Debug/Release par a par, que é o que resiste à carga
variável da máquina (as duas rodadas do par pegam quase o mesmo vizinho).

    python3 -I docs/evidencias/32/resumir.py > docs/evidencias/32/medidas/resumo.md
"""

import glob
import os
import re
import statistics

AQUI = os.path.dirname(os.path.abspath(__file__))


def numero(valor):
    return ("%.2f" % valor if valor < 1 else "%.1f" % valor).replace(".", ",")


def celula(valores):
    return "%s s (%s a %s)" % (
        numero(statistics.median(valores)),
        numero(min(valores)),
        numero(max(valores)),
    )


def linha(nome, pares):
    debug = [d for d, _ in pares]
    release = [r for _, r in pares]
    razoes = [d / r for d, r in pares if r > 0]
    mais_rapido = sum(1 for d, r in pares if r < d)
    return "| %s | %s | %s | %s× | %d de %d |" % (
        nome,
        celula(debug),
        celula(release),
        ("%.1f" % statistics.median(razoes)).replace(".", ","),
        mais_rapido,
        len(pares),
    )


def etapas():
    """{(motor, faixa, campo): [(debug, release), ...]}"""
    pares = {}
    for caminho in sorted(glob.glob(os.path.join(AQUI, "medidas", "etapas-*.txt"))):
        vistos = {}
        for texto in open(caminho, encoding="utf-8"):
            partes = texto.split()
            if len(partes) < 4 or partes[0] not in ("vozes", "parakeet"):
                continue
            motor, config, faixa = partes[:3]
            campos = dict(p.split("=", 1) for p in partes[3:])
            vistos.setdefault((motor, faixa, config), []).append(campos)
        for (motor, faixa, config), rodadas in vistos.items():
            if config != "debug":
                continue
            for debug, release in zip(rodadas, vistos.get((motor, faixa, "release"), [])):
                for campo in debug:
                    pares.setdefault((motor, faixa, campo), []).append(
                        (float(debug[campo]), float(release[campo]))
                    )
    return pares


def espera():
    """{(caminho, campo): [(debug, release), ...]}"""
    pares = {}
    for caminho in sorted(glob.glob(os.path.join(AQUI, "medidas", "espera-*.txt"))):
        rodadas = {}
        atual = None
        for texto in open(caminho, encoding="utf-8"):
            inicio = re.match(r"rodada (\d+) · (\w+) ·", texto)
            if inicio:
                atual = (int(inicio[1]), inicio[2])
                continue
            medida = re.match(r"(ao vivo|só ao parar)[^:]*: ([\d.]+) s \((.*)\)", texto)
            if not medida or atual is None:
                continue
            campos = {"total": float(medida[2])}
            for nome, valor in re.findall(r"(\w+) ([\d.]+) s", medida[3]):
                campos[nome] = float(valor)
            rodadas.setdefault(atual, {})[medida[1]] = campos
        for (rodada, config), medidas in sorted(rodadas.items()):
            if config != "debug" or (rodada, "release") not in rodadas:
                continue
            for modo, debug in medidas.items():
                release = rodadas[(rodada, "release")][modo]
                for campo in ("total", "separatingVoices", "transcribing"):
                    if campo in debug and campo in release:
                        pares.setdefault((modo, campo), []).append((debug[campo], release[campo]))
    return pares


def tabela(titulo, linhas):
    print("| %s | Debug: mediana (mín. a máx.) | Release: mediana (mín. a máx.) | Debug ÷ Release |"
          " Pares com o Release mais rápido |" % titulo)
    print("|---|---:|---:|---:|---:|")
    for texto in linhas:
        print(texto)
    print()


def main():
    medidas = etapas()
    nomes = {"longa": "625 s", "hora": "1 h"}
    campos = [
        ("total", "total"),
        ("modelos", "carga dos modelos"),
        ("audio", "carga do áudio"),
        ("segmentacao", "segmentação ¹"),
        ("embeddings", "embeddings ¹"),
        ("preparo", "segmentação e embeddings juntos (relógio)"),
        ("agrupamento", "agrupamento (AHC e VBx)"),
        ("reconstrucao", "reconstrução"),
    ]
    for faixa in ("longa", "hora"):
        tabela(
            "Separação de vozes, faixa de %s" % nomes[faixa],
            [linha(rotulo, medidas[("vozes", faixa, campo)]) for campo, rotulo in campos],
        )
    print("¹ Os dois andam ao mesmo tempo no FluidAudio, e os embeddings consomem o que a segmentação"
          " entrega: o tempo deles inclui essa espera.")
    print()
    tabela(
        "Parakeet por arquivo",
        [
            linha("%s, %s" % (nomes[faixa], rotulo), medidas[("parakeet", faixa, campo)])
            for faixa in ("longa", "hora")
            for campo, rotulo in (
                ("total", "total"),
                ("modelos", "carga dos modelos"),
                ("decodificacao", "decodificação"),
                ("trechos", "montagem dos trechos"),
            )
        ],
    )
    wer = sorted(
        {
            (faixa, config, valor)
            for caminho in glob.glob(os.path.join(AQUI, "medidas", "etapas-*.txt"))
            for config, faixa, valor in re.findall(
                r"^parakeet (\w+) (\w+) .*?wer=([\d.]+)", open(caminho, encoding="utf-8").read(), re.M
            )
        }
    )
    print("WER do Parakeet (%): " + "; ".join("%s %s %s" % (nomes[f], c, v) for f, c, v in wer))
    print()
    parou = espera()
    rotulos = {"total": "do parar ao documento", "separatingVoices": "só a separação de vozes",
               "transcribing": "só a transcrição"}
    tabela(
        "Espera depois de parar (30 min, duas faixas)",
        [
            linha("%s, %s" % ("ao vivo (padrão)" if modo == "ao vivo" else "só ao parar", rotulos[campo]),
                  parou[(modo, campo)])
            for modo in ("ao vivo", "só ao parar")
            for campo in ("total", "separatingVoices", "transcribing")
            if (modo, campo) in parou and not (modo == "ao vivo" and campo == "transcribing")
        ],
    )


if __name__ == "__main__":
    main()
