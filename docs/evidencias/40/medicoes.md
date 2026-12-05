# Ticket 40 · Medidas do filtro e do nivelamento

Medido em 05/12/2026, antes de ligar qualquer coisa, num MacBook com Apple M5, 16 GB, macOS 27.2.1, em Release (`swift test -c release -Xswiftc -enable-testing`). **Ao mesmo tempo, outras três sessões compilavam e mediam no mesmo Mac** (carga média entre 4 e 10): os tempos valem para comparar lados medidos juntos, não como absolutos. Os WER são do mesmo áudio e não dependem da carga.

## Método

- **Material, só sintético.** A Prova A2 (`~/TimbroProvas/A2/sintetico`) e o [`gerar-material.py`](gerar-material.py), que escreve em `~/TimbroProvas/39/` (fora do git) com `say -o` e só a biblioteca padrão:
  - **limpo:** `1voz`, `3vozes` e duas faixas novas com outras vozes pt-BR (`nova-uma`, `nova-tres`), com ruído rosa a −72 dBFS;
  - **degradado:** cada uma com a fala a −35 dBFS (`-baixa`), com zumbido de 60, 120 e 180 Hz (`-zumbido`), com ruído a −45 dBFS (`-ruido45`) e com as três coisas (`-pior`), mais `1voz-ruido` e `3vozes-ruido` da A2.
- **Lados:** a faixa crua, só o passa-altas, e o filtro inteiro (passa-altas, nível e limitador, pelo `AudioPreparation` do app).
- **Motores:** Parakeet Ultra e Apple por arquivo, pelas classes do app. Os pesos são os do cache do spike, lidos por atalhos.
- **WER:** o normalizador do spike. O de um conjunto é a soma dos erros sobre a soma das palavras (574 no limpo, 2634 no degradado).
- **Vozes:** a separação de vozes do app (`FluidAudioDiarizer`), com a régua do ticket 09.
- **Reproduzir:** `python3 -I docs/evidencias/40/gerar-material.py` e depois `swift test … --filter RealFilterTests` com as variáveis de `RealPrep` ([`RealPrepSupport.swift`](../../../Packages/TimbroKit/Tests/TimbroKitTests/RealPrepSupport.swift)).

## WER

| motor | conjunto | cru | só passa-altas | filtro inteiro |
|---|---|---|---|---|
| Ultra | limpo | 3,3 % (19/574) | 4,2 % (24/574) | 4,2 % (24/574) |
| Ultra | degradado | 5,4 % (143/2634) | 5,3 % (139/2634) | 5,3 % (139/2634) |
| Apple | limpo | 15,0 % (86/574) | 14,8 % (85/574) | 14,8 % (85/574) |
| Apple | degradado | 17,2 % (454/2634) | 17,2 % (453/2634) | 17,8 % (470/2634) |

Contra a regra:

| motor | degradado (pede −5 % relativo) | limpo (pede no máximo +0,3 ponto) |
|---|---|---|
| Ultra | −2,8 % relativo ✗ | +0,9 ponto ✗ |
| Apple | +3,5 % relativo (piorou) ✗ | −0,2 ponto ✓ |

Faixa a faixa (as colunas são cru, passa-altas, filtro; o ganho é o do nivelamento, com o piso e o nível da fala medidos depois do passa-altas):

| faixa | Ultra | Apple | ganho (dB) | piso → fala (dBFS) |
|---|---|---|---|---|
| filtro/1voz | 1,8 · 1,8 · 1,8 | 7,7 · 8,3 · 8,3 | 0 | −75 → −17 |
| filtro/3vozes | 5,9 · 6,5 · 6,5 | 16,0 · 16,0 · 16,0 | 0 | −75 → −21 |
| filtro/nova-uma | 4,5 · 5,3 · 5,3 | 13,6 · 12,1 · 12,1 | 0 | −75 → −20 |
| filtro/nova-tres | 0,0 · 2,9 · 2,9 | 26,9 · 26,9 · 26,9 | 0 | −75 → −21 |
| filtro/1voz-baixa | 1,8 · 1,8 · 1,8 | 7,7 · 7,1 · 7,7 | +11,7 | −73 → −35 |
| filtro/1voz-zumbido | 3,0 · 1,8 · 1,8 | 7,7 · 8,3 · 8,3 | 0 | −37 → −16 |
| filtro/1voz-ruido45 | 1,2 · 1,2 · 1,2 | 7,1 · 7,1 · 7,1 | 0 | −48 → −17 |
| filtro/1voz-pior | 5,9 · 5,9 · 5,9 | 10,1 · 11,8 · 11,8 | 0 | −43 → −33 |
| filtro/3vozes-baixa | 7,7 · 7,1 · 7,1 | 23,1 · 21,3 · 25,4 | +12 | −73 → −35 |
| filtro/3vozes-zumbido | 10,1 · 9,5 · 9,5 | 15,4 · 16,0 · 16,0 | 0 | −38 → −19 |
| filtro/3vozes-ruido45 | 6,5 · 5,9 · 5,9 | 20,1 · 17,8 · 17,8 | 0 | −48 → −20 |
| filtro/3vozes-pior | 9,5 · 8,9 · 8,9 | 24,9 · 24,9 · 24,9 | 0 | −43 → −33 |
| filtro/nova-uma-baixa | 5,3 · 5,3 · 6,1 | 14,4 · 15,2 · 15,9 | +12 | −73 → −35 |
| filtro/nova-uma-zumbido | 4,5 · 6,8 · 6,8 | 13,6 · 11,4 · 11,4 | 0 | −38 → −19 |
| filtro/nova-uma-ruido45 | 6,8 · 6,8 · 6,8 | 14,4 · 16,7 · 16,7 | 0 | −48 → −19 |
| filtro/nova-uma-pior | 10,6 · 9,1 · 9,1 | 27,3 · 34,1 · 34,1 | 0 | −43 → −33 |
| filtro/nova-tres-baixa | 0,0 · 1,9 · 1,0 | 25,0 · 23,1 · 30,8 | +12 | −73 → −36 |
| filtro/nova-tres-zumbido | 1,0 · 0,0 · 0,0 | 24,0 · 26,9 · 26,9 | 0 | −38 → −20 |
| filtro/nova-tres-ruido45 | 2,9 · 0,0 · 0,0 | 27,9 · 25,0 · 25,0 | 0 | −48 → −21 |
| filtro/nova-tres-pior | 6,7 · 10,6 · 10,6 | 33,7 · 32,7 · 32,7 | 0 | −44 → −33 |
| a2/1voz-ruido | 4,1 · 3,6 · 3,6 | 10,1 · 10,1 · 10,1 | 0 | −38 → −17 |
| a2/3vozes-ruido | 7,1 · 7,1 · 7,1 | 20,1 · 17,2 · 17,2 | 0 | −42 → −20 |

O que os números dizem:

- **O passa-altas quase não muda nada** no Parakeet no degradado (4 erros a menos em 2634), e no limpo custa 5 erros em 574. As faixas curtas oscilam de 1 a 5 pontos para os dois lados: é ruído de motor, não ganho.
- **O nivelamento só agiu nas faixas `-baixa`** (+12 dB). Nelas, a Apple piorou em duas de três, e o Parakeet ficou igual ou pior: os dois motores já lidam com fala baixa em silêncio.
- Nas faixas **`-pior`** (fala a −35 com ruído a −45 a −50), o piso já está acima de −50 dBFS, e a regra não deixa subir o volume.

## Separação de vozes (ticket 33)

Grupos com pelo menos 1 s de fala / fala no grupo certo:

| faixa | cru | só passa-altas | filtro inteiro |
|---|---|---|---|
| filtro/3vozes | 3 / 89,9 % | 3 / 89,8 % | 3 / 89,8 % |
| filtro/3vozes-baixa | 3 / 89,7 % | 3 / 89,8 % | 3 / 89,8 % |
| filtro/3vozes-zumbido | 3 / 89,9 % | 3 / 89,8 % | 3 / 89,8 % |
| filtro/3vozes-ruido45 | 3 / 89,8 % | 3 / 89,8 % | 3 / 89,8 % |
| filtro/3vozes-pior | 3 / 90,8 % | 3 / 91,1 % | 3 / 91,1 % |
| filtro/nova-tres | 2 / 59,7 % | 3 / 71,3 % | 3 / 71,3 % |
| filtro/nova-tres-baixa | 2 / 59,7 % | 2 / 59,5 % | 2 / 59,5 % |
| filtro/nova-tres-zumbido | 2 / 59,7 % | 2 / 51,9 % | 2 / 51,9 % |
| filtro/nova-tres-ruido45 | 3 / 84,2 % | 3 / 83,5 % | 3 / 83,5 % |
| filtro/nova-tres-pior | 2 / 59,9 % | 2 / 60,1 % | 2 / 60,1 % |
| a2/3vozes-ruido | 3 / 89,8 % | 3 / 89,7 % | 3 / 89,7 % |

Nas faixas em que o separador acerta (3vozes), o filtro não muda nada. Na `nova-tres`, em que ele erra, o filtro às vezes ajuda (59,7 → 71,3 %) e às vezes atrapalha (59,7 → 51,9 %). A separação continua na faixa original.

## Custo

Na `longa` da A2 (625 s), preparo e motor medidos juntos, três vezes:

| repetição | motor | motor na faixa crua | preparo (tempo / CPU) | motor na cópia filtrada | carga média |
|---|---|---|---|---|---|
| 1 | Ultra | 3,60 s | 0,12 s / 0,12 s | 3,63 s | 4,0 |
| 1 | Apple | 8,45 s | 0,13 s / 0,13 s | 8,51 s | 4,0 |
| 2 | Ultra | 2,40 s | 0,13 s / 0,12 s | 2,26 s | 4,2 |
| 2 | Apple | 6,32 s | 0,11 s / 0,10 s | 6,64 s | 4,2 |
| 3 | Ultra | 2,54 s | 0,13 s / 0,12 s | 2,55 s | 4,4 |
| 3 | Apple | 6,85 s | 0,12 s / 0,11 s | 7,70 s | 4,5 |

O preparo custa cerca de 0,2 ms por segundo de áudio (RTF 0,0002).

## Decisão

**Construído e desligado por padrão.** `processing.audioPrep.filter` liga: `defaults write com.kauanbarateli.timbro processing.audioPrep.filter -bool true`. A regra pedia 5 % relativo de ganho no degradado sem piorar o limpo em mais de 0,3 ponto, nos dois motores; nenhum dos dois motores cumpriu as duas partes.

- **Caminho ao vivo:** não integrado. A regra do ticket pedia medir ao vivo só se o por arquivo passasse (ou se o custo fosse desprezível e ajudasse), e o por arquivo não ajuda.
- **Para o `make eval` (ticket 36):** uma coluna "com filtro" é o `AudioPreparation(filter: true)` antes do motor.
