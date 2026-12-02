# Evidências do ticket 01 · Esqueleto do app e do repositório

O agente que fez o ticket não tem gravação de tela nem acessibilidade e não aceita diálogos de permissão do macOS pelo Kauan. Por isso `screencapture` não funciona aqui e **as capturas do ícone sobre o Firefox em tela cheia estão pendentes de você** (seção "Para o Kauan conferir de manhã"). O restante foi verificado sem permissões especiais, pelos arquivos desta pasta.

## O que está aqui

| Arquivo | O que prova |
|---|---|
| `make-test.txt` | Saída do `make test`: 16 testes do `TimbroKit` (Swift Testing) e 14 da extensão (vitest), exit 0. |
| `assinatura.txt` | `codesign -dvv` do `Timbro.app` gerado: assinado com Apple Development (team e e-mail omitidos). |
| `verificacao-foco.txt` | Saída de `verificar-foco.sh`: com o ícone clicado e o painel aberto, o app da frente e o pid não mudam, tanto num app de teste em tela cheia nativa quanto no Firefox em tela cheia. O ícone e o painel aparecem como janelas de nível 3 (flutuante) na tela. |
| `estado-das-janelas.json` | Despejo do estado das janelas do Timbro (`dump-state`): painéis não ativam, nível, Spaces. |
| `painel-gravar-reuniao.png` | O painel **Gravar reunião** desenhado fora da tela em 2x (`Timbro --render-controls`). |
| `comparacao-com-o-quadro.png` | Quadro 02 "Controles rápidos" (Figma 6-95), render e diferença, lado a lado em 3x. |

Scripts de apoio: `verificar-foco.sh`, `timbro-debug.swift`, `estado-das-janelas.swift`, `tela-cheia-de-teste.swift`.

## Reproduzir a verificação de foco

```bash
docs/evidencias/01/verificar-foco.sh
```

Gera o app, abre um app de teste em tela cheia nativa e depois o Firefox em modo quiosque com um perfil temporário (não toca no seu perfil), simula o clique no ícone e imprime o app da frente e as janelas do Timbro antes e depois. Ocupa a tela por cerca de 40 s. O clique é simulado dentro do próprio Timbro (build Debug), pelo mesmo caminho do mouse.

## Para o Kauan conferir de manhã

`CGPreflightScreenCaptureAccess()` devolveu `false` para a sessão do agente, então a gravação de tela não está concedida a ele e as capturas ficam com você. Na pasta do worktree:

```bash
make run
```

```bash
codesign -dvv build/DerivedData/Build/Products/Debug/Timbro.app 2>&1 | grep -E 'Authority|Identifier'
```

1. Abra o Firefox, entre em tela cheia (⌃⌘F) e abra uma página qualquer. O ícone Redondo deve ficar visível no canto superior direito, sobre o Firefox.
2. Capture com ⇧⌘5 e salve em `docs/evidencias/01/icone-sobre-firefox-tela-cheia.png`.
3. Clique no ícone com o mouse de verdade. O painel **Gravar reunião** abre ao lado e o Firefox continua com o foco (a barra de abas e de endereço não ficam inativas). Capture de novo e salve em `docs/evidencias/01/painel-aberto-sobre-firefox.png`.
4. Clique fora do painel para ver se ele fecha. Confira o ícone no Dock e o item na barra de menus.

No build Debug, `Timbro --open-controls` abre o painel na largada, sem clique.

## Ganchos de verificação (só no build Debug)

- `Timbro --render-controls arquivo.png [escala]` desenha o painel fora da tela e encerra.
- `timbro-debug.swift click-icon | drag-icon dx dy | dump-state arquivo.json` simula clique e arraste no ícone e despeja o estado das janelas, via notificações distribuídas que só existem em Debug.

## O que a verificação sem permissões não cobre

- Clique real do mouse (a não ativação de cliques reais depende do WindowServer; o caminho simulado é o mesmo código, mas não é o evento real).
- Aparência real do ícone no Dock e na barra de menus.
- Fechar o painel clicando fora com o mouse de verdade, e estados de hover num painel que nunca vira janela principal.
