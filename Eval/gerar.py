#!/usr/bin/env python3
"""Gera o corpus sintético da avaliação de transcrição (ticket 36).

    /usr/bin/python3 -I Eval/gerar.py [pasta] [--forcar] [--so id,id]

A pasta padrão é ~/TimbroProvas/36, fora do git. Cada clipe vira:

    <pasta>/<clipe>/microphone.caf   a faixa do microfone (Você), PCM 16 bits, mono, 16 kHz
    <pasta>/<clipe>/meeting.caf      a faixa da reunião (2 ou 3 outras vozes), na mesma linha do tempo
    <pasta>/<clipe>/verdade.json     referências por faixa, falas com os tempos, quem fala e os termos

Tudo é inventado. O `say` só grava em arquivo (`-o`): nada toca no alto-falante. A geração é
determinística: o mesmo roteiro, no mesmo macOS, dá os mesmos arquivos. Um clipe só é refeito quando
o roteiro, este gerador ou o macOS mudam. Os clipes "reaproveitado" saem das faixas sintéticas dos
tickets 04 e 31, quando existem em ~/TimbroProvas.

Só biblioteca padrão do Python do sistema e as ferramentas do macOS (`say`, `afconvert`).
"""
import array, hashlib, json, math, os, random, shutil, subprocess, sys, tempfile, wave

RATE = 16_000
RAIZ = os.path.dirname(os.path.abspath(__file__))
ROTEIROS = os.path.join(RAIZ, "roteiros")
A2 = os.path.expanduser("~/TimbroProvas/A2/sintetico")
T31 = os.path.expanduser("~/TimbroProvas/31/termos")

# Nível da fala de cada turno no conjunto limpo, em dBFS (RMS), e o teto de pico.
NIVEL_FALA = -23.0
TETO = 10 ** (-1.0 / 20)

# Os nomes que o corpus do ticket 31 dizia, para os clipes reaproveitados dele.
TERMOS_T31 = ["Araponga", "Supabase", "Thaís Vasconcellos", "Rennan Queiroga", "Grafana",
              "Kubernetes", "Vercel", "Ubiratã", "Quixaba", "FluidAudio", "Xavier Brotas", "Yasmin"]
AUSENTES_T31 = ["Datadog", "Zendesk", "Itamaracá", "Mercúrio"]


def ler_json(caminho):
    with open(caminho, encoding="utf-8") as arquivo:
        return json.load(arquivo)


# --- Amostras ------------------------------------------------------------------------------------

def silencio(segundos):
    return array.array("h", bytes(2 * int(round(segundos * RATE))))


def rms(amostras):
    if not len(amostras):
        return 0.0
    return math.sqrt(sum(v * v for v in amostras) / len(amostras)) / 32768


def dbfs(valor):
    return 20 * math.log10(valor) if valor > 0 else -200.0


def amplitude(db):
    return 10 ** (db / 20)


def escalar(amostras, ganho):
    limite = TETO * 32767
    return array.array("h", [int(max(-limite, min(limite, v * ganho))) for v in amostras])


def para_nivel(amostras, alvo_db):
    atual = rms(amostras)
    if atual == 0:
        return amostras
    pico = max(abs(v) for v in amostras) / 32768
    ganho = min(amplitude(alvo_db) / atual, TETO / pico)
    return escalar(amostras, ganho)


def somar(base, extra, inicio=0):
    """Soma `extra` em `base` a partir do quadro `inicio`."""
    for indice, valor in enumerate(extra):
        posicao = inicio + indice
        if posicao >= len(base):
            break
        base[posicao] = max(-32768, min(32767, base[posicao] + valor))


def ruido(quadros, nivel_db, semente, cor="rosa"):
    """Ruído de uma cor, no nível pedido (RMS). "rosa" é o filtro de Paul Kellet sobre ruído branco."""
    sorteio = random.Random(semente)
    saida = [0.0] * quadros
    b0 = b1 = b2 = 0.0
    for i in range(quadros):
        branco = sorteio.uniform(-1, 1)
        if cor == "rosa":
            b0 = 0.99765 * b0 + branco * 0.0990460
            b1 = 0.96300 * b1 + branco * 0.2965164
            b2 = 0.57000 * b2 + branco * 1.0526913
            saida[i] = b0 + b1 + b2 + branco * 0.1848
        else:
            saida[i] = branco
    energia = math.sqrt(sum(v * v for v in saida) / quadros)
    ganho = amplitude(nivel_db) / energia * 32768
    return array.array("h", [int(max(-32768, min(32767, v * ganho))) for v in saida])


def zumbido(quadros, parciais):
    """Soma de senoides (frequência, nível RMS em dBFS)."""
    saida = array.array("h", bytes(2 * quadros))
    periodo = RATE // 20  # 60 Hz e os seus múltiplos fecham ciclo inteiro em 800 quadros
    ciclo = [0.0] * periodo
    for frequencia, nivel in parciais:
        pico = amplitude(nivel) * math.sqrt(2) * 32767
        for i in range(periodo):
            ciclo[i] += pico * math.sin(2 * math.pi * frequencia * i / RATE)
    for i in range(quadros):
        saida[i] = int(ciclo[i % periodo])
    return saida


def vazamento(reuniao):
    """O que o microfone ouve do alto-falante: o caminho direto com 45 ms de atraso, algumas
    reflexões e uma cauda curta de reverberação."""
    toques = [(0.045, 1.0), (0.058, 0.5), (0.073, 0.35), (0.101, 0.25), (0.139, 0.15)]
    eco = [0.0] * len(reuniao)
    for atraso, peso in toques:
        d = int(round(atraso * RATE))
        for i in range(d, len(reuniao)):
            eco[i] += peso * reuniao[i - d]
    pente, volta = int(round(0.031 * RATE)), 0.35
    for i in range(pente, len(eco)):
        eco[i] += volta * eco[i - pente]
    return eco


def aplicar_vazamento(microfone, reuniao, trechos_da_reuniao, nivel_relativo_db=-15.0):
    eco = vazamento(reuniao)
    fala_eco = [eco[i] for a, b in trechos_da_reuniao for i in range(a, min(b, len(eco)))]
    fala = [reuniao[i] for a, b in trechos_da_reuniao for i in range(a, min(b, len(reuniao)))]
    energia = lambda x: math.sqrt(sum(v * v for v in x) / max(1, len(x)))
    ganho = energia(fala) * amplitude(nivel_relativo_db) / energia(fala_eco)
    saida = array.array("h", microfone)
    for i in range(len(saida)):
        saida[i] = int(max(-32768, min(32767, saida[i] + eco[i] * ganho)))
    return saida


# --- Arquivos ------------------------------------------------------------------------------------

def ler_wav(caminho):
    with wave.open(caminho, "rb") as entrada:
        assert entrada.getframerate() == RATE and entrada.getnchannels() == 1
        amostras = array.array("h")
        amostras.frombytes(entrada.readframes(entrada.getnframes()))
    return amostras


def converter_para_wav(origem, destino):
    subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16@%d" % RATE, "-c", "1", origem, destino],
                   check=True)


def ler_audio(caminho, temporaria):
    wav = os.path.join(temporaria, "leitura.wav")
    converter_para_wav(caminho, wav)
    return ler_wav(wav)


def escrever_caf(amostras, caminho, temporaria):
    wav = os.path.join(temporaria, "escrita.wav")
    with wave.open(wav, "wb") as saida:
        saida.setnchannels(1)
        saida.setsampwidth(2)
        saida.setframerate(RATE)
        saida.writeframes(amostras.tobytes())
    subprocess.run(["afconvert", "-f", "caff", "-d", "LEI16@%d" % RATE, "-c", "1", wav, caminho],
                   check=True)


class Voz:
    """O `say` de cada fala, guardado por voz e texto para não sintetizar duas vezes."""

    def __init__(self, cache, temporaria):
        self.cache, self.temporaria = cache, temporaria
        os.makedirs(cache, exist_ok=True)

    def falar(self, voz, texto):
        chave = hashlib.sha256((versao_do_macos() + "\n" + voz + "\n" + texto).encode()).hexdigest()
        guardado = os.path.join(self.cache, chave + ".wav")
        if not os.path.exists(guardado):
            aiff = os.path.join(self.temporaria, "fala.aiff")
            subprocess.run(["say", "-v", voz, "-o", aiff, texto], check=True)
            converter_para_wav(aiff, guardado + ".tmp.wav")
            os.rename(guardado + ".tmp.wav", guardado)
        return aparar(ler_wav(guardado))


def aparar(amostras, limite=33):
    """Tira o silêncio quase digital do começo e do fim da fala, para os tempos serem da fala."""
    inicio, fim = 0, len(amostras)
    while inicio < fim and abs(amostras[inicio]) < limite:
        inicio += 1
    while fim > inicio and abs(amostras[fim - 1]) < limite:
        fim -= 1
    return amostras[inicio:fim]


_versao = None


def versao_do_macos():
    global _versao
    if _versao is None:
        _versao = subprocess.run(["sw_vers", "-productVersion"], check=True, capture_output=True,
                                 text=True).stdout.strip()
    return _versao


# --- Clipes --------------------------------------------------------------------------------------

def falas_sorteadas(roteiro, frases):
    sorteio = random.Random(roteiro["sorteio"]["semente"])
    quem = roteiro["sorteio"]["quem"]
    sacola, falas, anterior = [], [], None
    for _ in range(roteiro["sorteio"]["falas"]):
        falante = sorteio.choice([q for q in quem if q != anterior])
        anterior = falante
        textos = []
        for _ in range(sorteio.choice([1, 1, 2])):
            if not sacola:
                sacola = list(frases)
                sorteio.shuffle(sacola)
            textos.append(sacola.pop())
        falas.append({"quem": falante, "texto": " ".join(textos)})
    return falas + roteiro.get("depois", [])


def montar(roteiro, voz, frases):
    falas = roteiro["falas"] if "falas" in roteiro else falas_sorteadas(roteiro, frases)
    sorteio = random.Random(roteiro.get("semente", roteiro.get("sorteio", {}).get("semente", 1)))
    posicoes, fim_anterior, fim_maximo = [], 0.0, 0.0
    for fala in falas:
        faixa = "microphone" if fala["quem"] == "voce" else "meeting"
        amostras = para_nivel(voz.falar(roteiro["vozes"][fala["quem"]], fala["texto"]), NIVEL_FALA)
        duracao = len(amostras) / RATE
        if "sobre" in fala:
            anterior = posicoes[-1]
            assert anterior["faixa"] != faixa, "sobreposição só entre faixas diferentes"
            inicio = fim_anterior - fala["sobre"]
        else:
            inicio = fim_maximo + (sorteio.uniform(0.35, 0.9) if posicoes else 0.5)
        fim_anterior = inicio + duracao
        fim_maximo = max(fim_maximo, fim_anterior)
        posicoes.append({"quem": fala["quem"], "faixa": faixa, "inicio": round(inicio, 3),
                         "fim": round(inicio + duracao, 3), "texto": fala["texto"],
                         "amostras": amostras})
    total = int(round((fim_maximo + 0.6) * RATE))
    faixas = {"microphone": array.array("h", bytes(2 * total)),
              "meeting": array.array("h", bytes(2 * total))}
    for posicao in posicoes:
        quadro = int(round(posicao["inicio"] * RATE))
        trecho = posicao.pop("amostras")
        faixas[posicao["faixa"]][quadro:quadro + len(trecho)] = trecho
    nivel_ruido = roteiro.get("ruido_mic_dbfs")
    if nivel_ruido is not None:
        somar(faixas["microphone"], ruido(total, nivel_ruido, 3))
    return faixas, posicoes


def trechos(falas, faixa):
    return [(int(f["inicio"] * RATE), int(f["fim"] * RATE)) for f in falas if f["faixa"] == faixa]


def degradar(faixas, falas):
    """Fala a −35 dBFS, zumbido de 60 Hz (com o segundo harmônico) e ruído rosa a −45 dBFS, nas
    duas faixas."""
    saida = {}
    for indice, (nome, amostras) in enumerate(faixas.items()):
        pedacos = array.array("h")
        for a, b in trechos(falas, nome):
            pedacos.extend(amostras[a:b])
        faixa = escalar(amostras, amplitude(-35.0) / rms(pedacos))
        somar(faixa, zumbido(len(faixa), [(60, -40.0), (120, -50.0)]))
        somar(faixa, ruido(len(faixa), -45.0, 100 + indice))
        saida[nome] = faixa
    return saida


def sem_fones(faixas, falas):
    microfone = aplicar_vazamento(faixas["microphone"], faixas["meeting"], trechos(falas, "meeting"))
    somar(microfone, ruido(len(microfone), -65.0, 7))
    return {"microphone": microfone, "meeting": faixas["meeting"]}


def referencias(falas):
    ordem = sorted(falas, key=lambda f: f["inicio"])
    return {faixa: " ".join(f["texto"] for f in ordem if f["faixa"] == faixa)
            for faixa in ("microphone", "meeting")}


def verdade(roteiro, falas, duracao, termos):
    return {"clipe": roteiro["clipe"], "conjunto": roteiro["conjunto"],
            "rapido": roteiro["rapido"], "duracao": round(duracao, 3),
            "referencias": referencias(falas),
            "falas": [{k: f[k] for k in ("quem", "faixa", "inicio", "fim", "texto")}
                      for f in sorted(falas, key=lambda f: f["inicio"])],
            "termos": termos["ditos"], "lista": termos["ditos"] + termos["ausentes"]}


def gravar_clipe(pasta, faixas, dados, assinatura, temporaria):
    destino = os.path.join(pasta, dados["clipe"])
    montando = destino + ".montando"
    shutil.rmtree(montando, ignore_errors=True)
    os.makedirs(montando)
    for nome, amostras in faixas.items():
        escrever_caf(amostras, os.path.join(montando, nome + ".caf"), temporaria)
    with open(os.path.join(montando, "verdade.json"), "w", encoding="utf-8") as arquivo:
        json.dump(dados, arquivo, ensure_ascii=False, indent=1)
        arquivo.write("\n")
    with open(os.path.join(montando, ".assinatura"), "w") as arquivo:
        arquivo.write(assinatura + "\n")
    shutil.rmtree(destino, ignore_errors=True)
    os.rename(montando, destino)


def em_dia(pasta, clipe, assinatura):
    try:
        with open(os.path.join(pasta, clipe, ".assinatura")) as arquivo:
            return arquivo.read().strip() == assinatura
    except OSError:
        return False


def assinar(*partes):
    resumo = hashlib.sha256()
    for parte in partes:
        resumo.update(parte if isinstance(parte, bytes) else str(parte).encode())
        resumo.update(b"\0")
    return resumo.hexdigest()


def carregar_roteiros():
    roteiros = {}
    for nome in sorted(os.listdir(ROTEIROS)):
        if nome.endswith(".json") and nome[:-5] not in ("termos", "frases"):
            roteiro = ler_json(os.path.join(ROTEIROS, nome))
            roteiro["clipe"] = nome[:-5]
            roteiro.setdefault("rapido", False)
            roteiros[roteiro["clipe"]] = roteiro
    return roteiros


def reaproveitados():
    """Os clipes que saem das faixas sintéticas dos tickets 04 e 31, se estão no Mac."""
    clipes = {}
    pedidos = [os.path.join(A2, n) for n in ("1voz.caf", "1voz.txt", "3vozes.caf", "3vozes.txt",
                                             "3vozes.verdade.json")]
    if all(os.path.exists(p) for p in pedidos):
        clipes["a2"] = pedidos
    for letra in ("a", "a-ruido", "b", "b-ruido"):
        pedidos = [os.path.join(T31, "termos-%s.caf" % letra), os.path.join(T31, "termos.txt")]
        if all(os.path.exists(p) for p in pedidos):
            clipes["t31-" + letra] = pedidos
    return clipes


def montar_reaproveitado(clipe, arquivos, temporaria):
    ler_texto = lambda caminho: open(caminho, encoding="utf-8").read().strip()
    if clipe == "a2":
        microfone = ler_audio(arquivos[0], temporaria)
        reuniao = ler_audio(arquivos[2], temporaria)
        total = max(len(microfone), len(reuniao))
        for faixa in (microfone, reuniao):
            faixa.extend(array.array("h", bytes(2 * (total - len(faixa)))))
        falas = [{"quem": "a2-" + t["pessoa"], "faixa": "meeting", "inicio": t["inicio"],
                  "fim": t["fim"], "texto": ""} for t in ler_json(arquivos[4])]
        textos = {"microphone": ler_texto(arquivos[1]), "meeting": ler_texto(arquivos[3])}
        termos = {"ditos": ["Timbro", "Markdown", "Mac", "Firefox", "Meet", "WhatsApp", "Orbe",
                            "Figma"], "ausentes": []}
    else:
        reuniao = ler_audio(arquivos[0], temporaria)
        microfone = array.array("h", bytes(2 * len(reuniao)))
        falas = []
        textos = {"microphone": "", "meeting": ler_texto(arquivos[1])}
        termos = {"ditos": TERMOS_T31, "ausentes": AUSENTES_T31}
    faixas = {"microphone": microfone, "meeting": reuniao}
    dados = {"clipe": clipe, "conjunto": "reaproveitado", "rapido": False,
             "duracao": round(len(reuniao) / RATE, 3), "referencias": textos, "falas": falas,
             "termos": termos["ditos"], "lista": termos["ditos"] + termos["ausentes"]}
    return faixas, dados


def main():
    argumentos = [a for a in sys.argv[1:] if not a.startswith("--")]
    forcar = "--forcar" in sys.argv
    so = None
    if "--so" in sys.argv:
        so = set(sys.argv[sys.argv.index("--so") + 1].split(","))
        argumentos = [a for a in argumentos if a != sys.argv[sys.argv.index("--so") + 1]]
    pasta = os.path.abspath(os.path.expanduser(argumentos[0] if argumentos else "~/TimbroProvas/36"))
    os.makedirs(pasta, exist_ok=True)
    temporaria = tempfile.mkdtemp(prefix="timbro-t36-")
    voz = Voz(os.path.join(pasta, ".say"), temporaria)
    termos = ler_json(os.path.join(ROTEIROS, "termos.json"))
    frases = ler_json(os.path.join(ROTEIROS, "frases.json"))["frases"]
    gerador = open(os.path.abspath(__file__), "rb").read()
    roteiros = carregar_roteiros()
    prontos = {}

    def montado(clipe):
        if clipe not in prontos:
            prontos[clipe] = montar(roteiros[clipe], voz, frases)
        return prontos[clipe]

    try:
        for clipe, roteiro in roteiros.items():
            if so and clipe not in so:
                continue
            origem = roteiros[roteiro["derivado"]] if "derivado" in roteiro else None
            assinatura = assinar(gerador, versao_do_macos(), json.dumps(roteiro, sort_keys=True),
                                 json.dumps(origem, sort_keys=True), json.dumps(termos),
                                 json.dumps(frases))
            if not forcar and em_dia(pasta, clipe, assinatura):
                continue
            if origem is None:
                faixas, falas = montado(clipe)
            else:
                faixas, falas = montado(roteiro["derivado"])
                transformar = {"degradado": degradar, "sem-fones": sem_fones}[roteiro["transformacao"]]
                faixas = transformar(faixas, falas)
            duracao = len(faixas["meeting"]) / RATE
            gravar_clipe(pasta, faixas, verdade(roteiro, falas, duracao, termos), assinatura,
                         temporaria)
            print("%-16s %7.1f s  %3d falas" % (clipe, duracao, len(falas)))
        for clipe, arquivos in reaproveitados().items():
            if so and clipe not in so:
                continue
            assinatura = assinar(gerador, *[open(a, "rb").read() for a in arquivos])
            if not forcar and em_dia(pasta, clipe, assinatura):
                continue
            faixas, dados = montar_reaproveitado(clipe, arquivos, temporaria)
            gravar_clipe(pasta, faixas, dados, assinatura, temporaria)
            print("%-16s %7.1f s  (reaproveitado)" % (clipe, dados["duracao"]))
    finally:
        shutil.rmtree(temporaria, ignore_errors=True)
    print("Corpus em %s" % pasta)


if __name__ == "__main__":
    main()
