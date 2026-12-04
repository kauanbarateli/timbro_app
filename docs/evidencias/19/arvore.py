#!/usr/bin/env python3
"""Lê os despejos de acessibilidade (`timbro-debug.swift dump-accessibility`) e de estado.

É a mesma árvore que o VoiceOver percorre, lida de dentro do processo. Subcomandos:

  arvore.py focused <json> <janela>        o rótulo do controle com o foco do teclado (ou "-")
  arvore.py controls <json> <janela>       os controles, na ordem de leitura: "papel: rótulo"
  arvore.py unlabeled <json> <janela...>   controles sem rótulo, título nem valor; sai com 1 se houver
  arvore.py tree <json> <janela>           a árvore compacta, para ler
  arvore.py scrub <arquivo...>             troca a pasta pessoal por ~ e pastas temporárias por <tmp>
  arvore.py review-names <json>            a revisão tem a lista "Grupos de voz" e o "Detalhes do grupo N"
  arvore.py settings-sidebar <json> [seção]  a barra "Seções dos ajustes" tem as sete seções, na ordem;
                                           com a seção, ela está escolhida, no título e no conteúdo
                                           (tickets 19 e 35)
  arvore.py announcements <estado.json>    os anúncios, um por linha, "(alto)" nos urgentes
  arvore.py announcements-in-order <txt> <linha...>   cada linha esperada aparece, na ordem
  arvore.py icon-screen <estado.json>      o número do monitor simulado que cobre o centro do ícone
  arvore.py inside <estado.json> <icone|painel>       a janela está inteira num monitor (com 40 pt de folga)
"""

import json
import os
import re
import sys

INTERACTIVE = {
    "AXButton",
    "AXMenuButton",
    "AXPopUpButton",
    "AXCheckBox",
    "AXRadioButton",
    "AXTextField",
    "AXTextArea",
    "AXSlider",
}


# As quatro setas internas de uma barra de rolagem do AppKit: o VoiceOver as trata como parte da
# barra (o usuário rola com o gesto ou as setas do teclado), não como controles da tela.
SCROLLER_PARTS = {"AXIncrementArrow", "AXDecrementArrow", "AXIncrementPage", "AXDecrementPage"}


def is_control(node):
    return node.get("role") in INTERACTIVE and node.get("subrole") not in SCROLLER_PARTS


def name_of(node):
    return node.get("label") or node.get("title") or node.get("value") or ""


def walk(node):
    yield node
    for child in node.get("children", []):
        yield from walk(child)


def window(path, name):
    return json.load(open(path))[name]


def focused(path, name):
    """O controle com o foco: o último nó marcado como focado que não é o contêiner."""
    nodes = [
        n
        for n in walk(window(path, name)["content"])
        if n.get("focused") and n.get("role") in INTERACTIVE
    ]
    return name_of(nodes[-1]) if nodes else "-"


def controls(path, name):
    for node in walk(window(path, name)["content"]):
        if is_control(node):
            state = []
            if node.get("selected"):
                state.append("selecionado")
            if node.get("enabled") is False:
                state.append("desligado")
            if node.get("value") and node.get("role") != "AXTextField" and node.get("label"):
                state.append("valor=" + node["value"])
            extra = f" [{', '.join(state)}]" if state else ""
            print(f"{node['role'][2:]}: {name_of(node) or '(SEM RÓTULO)'}{extra}")


def unlabeled(path, names):
    missing = []
    for name in names:
        for node in walk(window(path, name)["content"]):
            if is_control(node) and not name_of(node):
                missing.append(f"{name}: {node['role']}")
    for item in missing:
        print("sem rótulo:", item)
    return 1 if missing else 0


def clip(value):
    value = str(value).replace("\n", " ⏎ ")
    return value if len(value) <= 90 else value[:90] + "…"


def tree(path, name):
    win = window(path, name)
    head = {k: v for k, v in win.items() if k != "content"}
    print("==", name, head)

    def show(node, depth):
        keys = [
            k
            for k in (
                "role",
                "subrole",
                "label",
                "title",
                "value",
                "help",
                "focused",
                "selected",
                "enabled",
            )
            if k in node and node[k] is not False
        ]
        print("  " * depth + " | ".join(f"{k}={clip(node[k])}" for k in keys))
        for child in node.get("children", []):
            show(child, depth + 1)

    show(win["content"], 1)


def scrub(paths):
    home = os.path.expanduser("~")
    for path in paths:
        text = open(path, encoding="utf-8").read()
        text = text.replace(home, "~")
        text = re.sub(r"/(?:private/)?var/folders/[^\"\s,;)]*?/T/(?:tmp\.[A-Za-z0-9]+)?", "<tmp>/", text)
        text = re.sub(r"/(?:private/)?tmp/[^\"\s,;)]*", "<tmp>", text)
        open(path, "w", encoding="utf-8").write(text)


def review_names(path):
    children = window(path, "review")["content"].get("children", [])
    names = [n.get("label", "") for n in children]
    print("Grupos de voz" in names and any(n.startswith("Detalhes do grupo") for n in names))


SETTINGS_SECTIONS = [
    "Geral", "Ícone", "Transcrição", "Arquivos", "Organização", "Integrações", "Sobre"
]


def settings_sidebar(path, section=None):
    win = window(path, "settings")
    nodes = list(walk(win["content"]))
    outline = next(
        (n for n in nodes if n.get("role") == "AXOutline" and n.get("label") == "Seções dos ajustes"),
        {},
    )
    rows = [r for r in outline.get("children", []) if r.get("role") == "AXRow"]
    names = [
        next((n.get("value") for n in walk(r) if n.get("role") == "AXStaticText"), "") for r in rows
    ]
    ok = names == SETTINGS_SECTIONS
    if section:
        selected = [name for name, row in zip(names, rows) if row.get("selected")]
        content = any(n.get("role") == "AXScrollArea" and n.get("label") == section for n in nodes)
        ok = ok and selected == [section] and content and win.get("title") == section
    print(ok)


def announcements(path):
    for entry in json.load(open(path))["announcements"]:
        print(("(alto) " if entry["priority"] == "high" else "       ") + entry["text"])


def announcements_in_order(path, wanted):
    lines = [line.rstrip("\n") for line in open(path, encoding="utf-8")]
    index = 0
    for line in lines:
        if index < len(wanted) and line == wanted[index]:
            index += 1
    print(index == len(wanted))


def numbers(text):
    return [float(x) for x in re.findall(r"-?\d+(?:\.\d+)?", text)]


def icon_screen(path):
    state = json.load(open(path))
    x, y, w, h = numbers(state["icon"]["frame"])
    cx, cy = x + w / 2, y + h / 2
    for index, frame in enumerate(state["screens"]["visibleFrames"]):
        fx, fy, fw, fh = numbers(frame)
        if fx <= cx <= fx + fw and fy <= cy <= fy + fh:
            print(index)
            return
    print(-1)


def inside(path, which):
    state = json.load(open(path))
    x, y, w, h = numbers(state["icon"]["frame"] if which == "icone" else state["controls"]["frame"])
    slack = 40  # a sombra do painel passa um pouco da área visível
    print(
        any(
            fx - slack <= x and x + w <= fx + fw + slack and fy - slack <= y and y + h <= fy + fh + slack
            for fx, fy, fw, fh in (numbers(f) for f in state["screens"]["visibleFrames"])
        )
    )


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    command, rest = argv[1], argv[2:]
    if command == "focused":
        print(focused(*rest))
    elif command == "controls":
        controls(*rest)
    elif command == "unlabeled":
        return unlabeled(rest[0], rest[1:])
    elif command == "tree":
        tree(*rest)
    elif command == "scrub":
        scrub(rest)
    elif command == "review-names":
        review_names(*rest)
    elif command == "settings-sidebar":
        settings_sidebar(*rest)
    elif command == "announcements":
        announcements(*rest)
    elif command == "announcements-in-order":
        announcements_in_order(rest[0], rest[1:])
    elif command == "icon-screen":
        icon_screen(*rest)
    elif command == "inside":
        inside(*rest)
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
