#!/usr/bin/env python3
"""O estado do Timbro visto de fora, para o `make update` e o `make status` (ticket 32).

O build Release não tem os ganchos de depuração (`dump-state`), então o que se sabe vem do disco e
da lista de processos:

- o `manifesto.json` de cada sessão em ~/Library/Application Support/Timbro/Sessoes (o Debug e o
  Release dividem essa pasta);
- o `organizacao.json` de cada sessão (a organização pelo Claude em andamento);
- os processos do Timbro.

Só lê. Dos manifestos usa o estado e as horas: nunca imprime nada de uma reunião.

    app-state.py pids <executável do instalado>       os PIDs dele, um por linha
    app-state.py outros <executável do instalado>     os outros Timbros abertos: "PID caminho"
    app-state.py conferir <executável do instalado>   sai 0 se dá para fechar e trocar o instalado;
                                                      sai 3 e diz por quê se não dá
    app-state.py situacao <executável do instalado>   os processos, as sessões e o veredito

A pasta pessoal é a do ambiente (HOME). Só para testar: TIMBRO_PS troca o comando que lista os
processos (a saída é a de `ps -axww -o pid=,etime=,comm=`).
"""

import ctypes
import json
import os
import subprocess
import sys
import time
import uuid
from datetime import datetime

OCUPADO = {
    "recording": "está sendo gravada",
    "paused": "está com a gravação pausada",
    "processing": "está sendo processada",
}
NOMES_DE_ESTADO = {
    "recording": "gravando",
    "paused": "pausada",
    "processing": "processando",
    "reviewing": "em revisão",
    "saved": "salva",
    "kept": "guardada (Manter áudio)",
    "exportPending": "esperando a pasta de destino",
    "failed": "com falha",
}
# Uma pasta sem manifesto mexida há menos que isto pode ser uma sessão nascendo.
PASTA_NOVA = 300
# Um segundo Timbro só conta se não for o de um teste, com pastas e preferências próprias.
ARGUMENTOS_DE_TESTE = ("--fake-session", "--preferences-suite", "--render-")


def sessoes_em(home):
    return os.path.join(home, "Library", "Application Support", "Timbro", "Sessoes")


def caminho_do_processo(pid, comm):
    """O executável de verdade (proc_pidpath); se o macOS não disser, o que o `ps` mostrou."""
    try:
        libproc = ctypes.CDLL("/usr/lib/libproc.dylib")
        buffer = ctypes.create_string_buffer(4096)
        if libproc.proc_pidpath(pid, buffer, len(buffer)) > 0:
            return buffer.value.decode("utf-8", "replace")
    except OSError:
        pass
    return comm


def segundos(etime):
    """"[[dd-]hh:]mm:ss" em segundos."""
    dias = 0
    if "-" in etime:
        antes, etime = etime.split("-", 1)
        dias = int(antes)
    total = 0
    for parte in etime.split(":"):
        total = total * 60 + int(parte)
    return dias * 86400 + total


def processos():
    """[(pid, início em segundos desde 1970, executável)]."""
    comando = os.environ.get("TIMBRO_PS")
    argumentos = [comando] if comando else ["/bin/ps", "-axww", "-o", "pid=,etime=,comm="]
    saida = subprocess.run(argumentos, capture_output=True, text=True)
    if saida.returncode != 0 and not comando:
        raise RuntimeError("não consegui listar os processos (ps)")
    agora = time.time()
    lista = []
    for linha in saida.stdout.splitlines():
        partes = linha.strip().split(None, 2)
        if len(partes) != 3 or not partes[0].isdigit():
            continue
        pid = int(partes[0])
        if "Timbro" not in partes[2]:
            continue
        try:
            inicio = agora - segundos(partes[1])
        except ValueError:
            continue
        lista.append((pid, inicio, caminho_do_processo(pid, partes[2])))
    return lista


def do_instalado(executavel, lista):
    alvo = os.path.realpath(executavel)
    return [p for p in lista if os.path.realpath(p[2]) == alvo]


def argumentos_de(pid):
    saida = subprocess.run(
        ["/bin/ps", "-ww", "-o", "command=", "-p", str(pid)], capture_output=True, text=True
    )
    return saida.stdout


def outros_timbros(executavel, lista):
    alvo = os.path.realpath(executavel)
    outros = []
    for pid, inicio, caminho in lista:
        if os.path.realpath(caminho) == alvo:
            continue
        if not caminho.endswith("/Timbro.app/Contents/MacOS/Timbro"):
            continue
        argumentos = argumentos_de(pid)
        if any(marca in argumentos for marca in ARGUMENTOS_DE_TESTE):
            continue
        outros.append((pid, inicio, caminho))
    return outros


def data_iso(texto):
    try:
        return datetime.fromisoformat(texto.replace("Z", "+00:00")).timestamp()
    except (AttributeError, ValueError):
        return None


def ler_json(caminho):
    with open(caminho, "rb") as arquivo:
        return json.load(arquivo)


def mexida_ha_pouco(pasta, agora):
    momentos = [os.path.getmtime(pasta)]
    for nome in os.listdir(pasta):
        try:
            momentos.append(os.path.getmtime(os.path.join(pasta, nome)))
        except OSError:
            continue
    return agora - max(momentos) < PASTA_NOVA


def sessoes(home):
    """[(nome da pasta, caminho, manifesto ou None, erro de leitura ou None)]."""
    raiz = sessoes_em(home)
    try:
        nomes = sorted(os.listdir(raiz))
    except FileNotFoundError:
        return []
    lista = []
    for nome in nomes:
        pasta = os.path.join(raiz, nome)
        try:
            uuid.UUID(nome)
        except ValueError:
            continue
        if not os.path.isdir(pasta):
            continue
        manifesto, erro = None, None
        try:
            manifesto = ler_json(os.path.join(pasta, "manifesto.json"))
            if not isinstance(manifesto, dict) or not isinstance(manifesto.get("state"), str):
                manifesto, erro = None, "sem o estado"
        except FileNotFoundError:
            pass
        except (OSError, ValueError) as falha:
            erro = type(falha).__name__
        lista.append((nome, pasta, manifesto, erro))
    return lista


def apelido(nome, manifesto):
    """Como chamar a sessão sem dizer nada dela: a hora em que começou, ou o começo do nome."""
    inicio = data_iso(manifesto.get("startedAt")) if manifesto else None
    if inicio is None:
        return "a sessão " + nome[:8]
    quando = datetime.fromtimestamp(inicio)
    return "a reunião de " + quando.strftime("%d/%m às %Hh%M")


def conferir(home, executavel, lista):
    """(motivos para não trocar o instalado, avisos)."""
    agora = time.time()
    instalado = do_instalado(executavel, lista)
    aberto_desde = min((inicio for _, inicio, _ in instalado), default=None)
    motivos, avisos, ocupada = [], [], False

    def desde_que_abriu(manifesto):
        atualizado = data_iso(manifesto.get("updatedAt"))
        return aberto_desde is not None and (atualizado is None or atualizado >= aberto_desde - 2)

    for nome, pasta, manifesto, erro in sessoes(home):
        if erro:
            motivos.append(
                "não consegui ler o manifesto da sessão %s (%s): não dá para saber se ela está"
                " gravando. Pasta: %s" % (nome[:8], erro, pasta)
            )
            continue
        if manifesto is None:
            if mexida_ha_pouco(pasta, agora):
                motivos.append(
                    "a sessão %s não tem manifesto e a pasta mudou há menos de 5 min: pode ser uma"
                    " gravação começando." % nome[:8]
                )
            continue
        estado = manifesto["state"]
        chamada = apelido(nome, manifesto)
        if estado in OCUPADO:
            ocupada = True
            motivos.append("%s %s (manifesto: %s)." % (chamada, OCUPADO[estado], estado))
        elif estado == "reviewing" and desde_que_abriu(manifesto):
            motivos.append(
                "%s está em revisão de falantes no Timbro instalado: salve ou saia da revisão,"
                " ou as correções se perdem." % chamada
            )
        elif estado == "saved" and desde_que_abriu(manifesto):
            avisos.append(
                "%s ainda está aberta no Timbro instalado: depois de reabrir, Revisar falantes não"
                " volta para ela." % chamada
            )
        if aberto_desde is not None:
            try:
                registro = ler_json(os.path.join(pasta, "organizacao.json"))
            except (OSError, ValueError):
                registro = None
            if isinstance(registro, dict) and registro.get("stage") == "pending":
                motivos.append(
                    "o Claude está organizando %s: espere terminar (em geral, um ou dois"
                    " minutos)." % chamada
                )
    if ocupada and not instalado and not outros_timbros(executavel, lista):
        avisos.append(
            "Com o Timbro fechado, isso é uma gravação interrompida: abra o Timbro e escolha"
            " Processar o que foi gravado ou Descartar."
        )
    return [frase(m) for m in motivos], [frase(a) for a in avisos]


def frase(texto):
    return texto[:1].upper() + texto[1:]


def situacao(home, executavel, lista):
    instalado = do_instalado(executavel, lista)
    if instalado:
        for pid, inicio, _ in instalado:
            quando = datetime.fromtimestamp(inicio).strftime("%d/%m às %Hh%M")
            print("Aberto:      o instalado, PID %d, desde %s" % (pid, quando))
    else:
        print("Aberto:      o instalado não está aberto")
    for pid, _, caminho in outros_timbros(executavel, lista):
        print("Aberto:      outro Timbro, PID %d: %s" % (pid, caminho))
    contagem = {}
    for _, _, manifesto, erro in sessoes(home):
        estado = "ilegível" if erro else "sem manifesto" if manifesto is None else manifesto["state"]
        contagem[estado] = contagem.get(estado, 0) + 1
    if contagem:
        partes = ["%d %s" % (n, NOMES_DE_ESTADO.get(e, e)) for e, n in sorted(contagem.items())]
        print("Sessões:     " + ", ".join(partes))
    else:
        print("Sessões:     nenhuma guardada")
    motivos, avisos = conferir(home, executavel, lista)
    if motivos:
        print("Atualização: agora não")
        for motivo in motivos:
            print("             - " + motivo)
    else:
        print("Atualização: nada impede")
    for aviso in avisos:
        print("             aviso: " + aviso)


def main(argv):
    if len(argv) != 3 or argv[1] not in ("pids", "outros", "conferir", "situacao"):
        print(__doc__, file=sys.stderr)
        return 2
    acao, executavel = argv[1], argv[2]
    home = os.environ["HOME"]
    try:
        lista = processos()
        if acao == "pids":
            for pid, _, _ in do_instalado(executavel, lista):
                print(pid)
        elif acao == "outros":
            for pid, _, caminho in outros_timbros(executavel, lista):
                print("%d %s" % (pid, caminho))
        elif acao == "situacao":
            situacao(home, executavel, lista)
        else:
            motivos, avisos = conferir(home, executavel, lista)
            for aviso in avisos:
                print("aviso: " + aviso, file=sys.stderr)
            if motivos:
                print("Agora não dá para atualizar o Timbro:", file=sys.stderr)
                for motivo in motivos:
                    print("  - " + motivo, file=sys.stderr)
                return 3
    except (OSError, RuntimeError) as falha:
        print("erro: %s" % falha, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
