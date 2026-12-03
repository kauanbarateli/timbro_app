# 27 · Ícone que não parece gravando

**Status:** feito. Falta só ver o ícone numa reunião de verdade, que fica com o Kauan. Evidência em [docs/evidencias/27/README.md](../evidencias/27/README.md).

**Decisão (03/12):** a opção 1, a escala que se adapta ao ambiente, sem marca fixa (a marca fixa precisaria da aprovação visual do Kauan, que não foi dada).

**Como ficou.** O piso (a parte quieta) e o teto (a parte alta) saem dos últimos 6 s de som, e as barras desenham onde o som de agora cai entre os dois; abaixo de −50 dBFS continua sendo silêncio. Na sala barulhenta de mentira (ruído em −20 dBFS, fala até −10 dBFS), o ícone deixou de ficar no máximo em 75% dos quadros e passou a ir de 4% a 86% (barra direita do Timbro: de 49,9–52 para 17,4–46,9, no desenho de 100).

Contexto: [ticket 17](17-icones-flutuantes-e-aparencia.md) (ícones e amplitude) · [ticket 19](19-acessibilidade-e-acabamento.md) (monitores e Spaces) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** Em 03/12, às 14h, o Kauan gravou uma reunião real com o formato **Timbro**. O Mac tinha dois monitores, a tela era transmitida para o externo e havia três Spaces: Mesa 1, mais o Claude e o Maestri em tela cheia. O ícone estava à vista, mas não parecia gravando. Ao clicar nele, o painel mostrava a gravação correndo normalmente.

**O que se mediu, sem tocar no app em uso.**

- **A gravação estava sã.** As duas faixas tinham som e cresciam a cada segundo, os sinais do Meet chegavam e o manifesto dizia `recording`. O microfone não captava o som da reunião: a correlação dos envelopes entre as faixas foi 0,05.
- **A janela do ícone estava na tela.** Ela ficava no monitor externo, na camada flutuante (`CGWindowList`: na tela, camada 3), e não sumia por causa dos Spaces. "Monitores com Spaces separados" estava desligado.
- **As barras estavam paradas perto do máximo.** Medidas na captura e convertidas para o desenho de 100, davam 42 e 51. O máximo da gravação é 42 e 52; o repouso é 22 e 32, e o Reduzir Movimento, 28 e 36.
- **O microfone ficava quase sempre no teto do ícone.** Em janelas de 50 ms, nos últimos 2 minutos:

| Faixa | Tempo no teto (−18 dBFS ou mais) | Mediana | 10% mais baixos |
|---|---:|---:|---:|
| Microfone | 82% | −14 dBFS | −20 dBFS |
| Reunião | 64% | −13 dBFS | −69 dBFS |

**A causa provável.** `IconAmplitude` leva o RMS a uma escala fixa: −50 dBFS é o repouso, e de −18 dBFS para cima é o máximo. O ícone mostra a faixa mais alta das duas. Com um microfone que quase nunca desce do teto (ganho alto, ruído constante ou pessoas falando na sala), o nível fica preso em 1 e as barras param no máximo. O formato Timbro não tem cor nem marca de gravação: o único sinal é o movimento das barras. Parado, ele lembra o repouso, só que com as barras mais altas.

**Bloqueado por.** 17 (feito). **Trilha 2 · AFK + aprovação visual · 0,5 dia.** **Toca:** `TimbroKit/Interface` (`IconAmplitude`, `IconAmplitudeMeter`, `IconMotion`) e, se a decisão incluir uma marca fixa, o desenho dos formatos em `App/Sources/Timbro/FloatingIcon`. Não toca a captura, as faixas nem os sinais.

## O que decidir

1. **Escala que se adapta ao ambiente** (recomendado). O ícone acompanha a variação do som em vez do valor absoluto: o piso e o teto seguem, devagar, o ruído e os picos recentes. Num ambiente alto, as barras continuam subindo e descendo com a fala. Vale para os cinco formatos.
2. **Uma marca fixa de gravação no formato Timbro**, que não dependa do movimento. Precisa caber na identidade monocromática (D-decisões) e ser aprovada pelo Kauan.
3. As duas juntas.

Verifique também o nível de entrada do microfone em Ajustes do Sistema › Som. Um ganho no máximo explicaria o ruído constante em −20 dBFS, mas isso não dispensa a correção: o ícone precisa funcionar num ambiente barulhento.

## Critérios de aceite

- [x] Com uma fixture sintética de ruído constante em −20 dBFS e fala por cima até −10 dBFS, as barras variam visivelmente em todos os formatos. Teste do `IconAmplitudeMeter` e folha de quadros, como a `07-amplitude-timbro.png` (a nova é a `08-ambiente-barulhento.png`).
- [x] O repouso continua parado e de graça: sem relógio fora da gravação.
- [x] Um silêncio de verdade ainda abaixa as barras, e uma fala baixa num ambiente quieto ainda as levanta.
- [x] Reduzir Movimento continua sem animação. Se a opção 2 for escolhida, a marca fixa aparece também com ele.
- [x] Se houver marca fixa, a aprovação visual do Kauan fica registrada. (Não se aplica: sem marca fixa.)
- [x] A gravação continua igual. `make test` e `make lint` passam.

## Fora do recorte

O ícone entra no que é transmitido, porque o `FloatingIconPanel` não define `sharingType`: quem assiste ao compartilhamento de tela o vê. Esconder ou não é outra decisão. Ela foi levantada nesta investigação, mas não era o problema.

## Evidência

`docs/evidencias/27/`: as folhas de quadros antes e depois com a fixture sintética, os testes, `make test` e `make lint`. Nenhum áudio, captura ou nível de reunião real entra no git além dos números desta página.
