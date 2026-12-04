# Prova do reforço de termos em pt-BR (ticket 31)

O reforço de vocabulário por CTC do FluidAudio (`Documentation/ASR/CustomVocabulary.md`, "Approach 2") sobre o Parakeet v3 e o Ultra, em voz sintética. Rodado por `RealVocabularyBoostTests` (opcional), com os pesos do cache do spike, sem rede.

## Faixas e listas (tudo inventado)

- **roteiro:** as quatro faixas da prova A2 (`1voz`, `1voz-ruido`, `3vozes`, `3vozes-ruido`), cerca de 5 min.
- **nomes:** quatro faixas de nomes e projetos inventados, ditos por seis vozes do `say` (`gerar-termos.py`), cerca de 5 min.
- **Termos do roteiro (8):** Timbro, Markdown, Mac, Firefox, Meet, WhatsApp, Orbe, Figma.
- **Termos dos nomes (16):** Araponga, Supabase, Thaís Vasconcellos, Rennan Queiroga, Grafana, Kubernetes, Vercel, Ubiratã, Quixaba, FluidAudio, Xavier Brotas, Yasmin, e quatro que ninguém diz: Datadog, Zendesk, Itamaracá, Mercúrio.
- **Enchimento (~64 nomes e produtos que ninguém diz):** a lista `filler` do teste.

Três tipos de lista, cada um nas duas faixas: **certa** (os termos ditos), **errada** (a lista do outro corpus: nada dela é dito) e **grande** (a certa no meio do enchimento, uns 80 nomes). **Termos** conta quantas das vezes que um termo da lista certa foi dito ele saiu escrito certo (sem contar acentos). **Falsos positivos** conta termos da lista que apareceram no texto mais vezes do que foram ditos.

## Resultado, as duas faixas juntas

### Parakeet v3

| ajuste | lista | WER geral | termos | falsos positivos | trocas |
|---|---|---|---|---|---|
| sem reforço | — | 9.7 % | 57/116 | 0 | 0 |
| padrão do FluidAudio | certa | 6.6 % | 96/116 | 5 | 43 |
| padrão do FluidAudio | errada | 10.8 % | — | 18 | 18 |
| padrão do FluidAudio | grande | 10.9 % | 95/116 | 51 | 88 |
| peso 0, similaridade 0,70 (o "para ditado" do FluidAudio) | certa | 8.5 % | 75/116 | 4 | 22 |
| peso 0, similaridade 0,70 (o "para ditado" do FluidAudio) | errada | 10.2 % | — | 9 | 9 |
| peso 0, similaridade 0,70 (o "para ditado" do FluidAudio) | grande | 8.6 % | 75/116 | 3 | 21 |
| similaridade 0,65 | certa | 7.2 % | 87/116 | 5 | 35 |
| similaridade 0,65 | errada | 10.7 % | — | 16 | 16 |
| similaridade 0,65 | grande | 7.8 % | 85/116 | 8 | 36 |
| similaridade 0,75 | certa | 7.3 % | 86/116 | 5 | 34 |
| similaridade 0,75 | errada | 10.7 % | — | 15 | 15 |
| similaridade 0,75 | grande | 7.2 % | 84/116 | 1 | 28 |
| sem resgate acústico | certa | 6.4 % | 95/116 | 1 | 38 |
| sem resgate acústico | errada | 9.9 % | — | 3 | 3 |
| sem resgate acústico | grande | 10.9 % | 95/116 | 51 | 88 |
| termos curtos com menos peso | certa | 6.7 % | 95/116 | 4 | 41 |
| termos curtos com menos peso | errada | 10.6 % | — | 15 | 15 |
| termos curtos com menos peso | grande | 10.7 % | 95/116 | 49 | 86 |
| sem resgate, similaridade 0,65 | certa | 7.2 % | 85/116 | 0 | 28 |
| sem resgate, similaridade 0,65 | errada | 9.8 % | — | 1 | 1 |
| sem resgate, similaridade 0,65 | grande | 7.8 % | 85/116 | 8 | 36 |
| sem resgate, similaridade 0,70 | certa | 7.2 % | 85/116 | 0 | 28 |
| sem resgate, similaridade 0,70 | errada | 9.7 % | — | 0 | 0 |
| sem resgate, similaridade 0,70 | grande | 7.5 % | 85/116 | 4 | 32 |
| **sem resgate, similaridade 0,75 (escolhido)** | certa | 7.2 % | 84/116 | 0 | 27 |
| **sem resgate, similaridade 0,75 (escolhido)** | errada | 9.7 % | — | 0 | 0 |
| **sem resgate, similaridade 0,75 (escolhido)** | grande | 7.2 % | 84/116 | 1 | 28 |

### Parakeet Ultra

| ajuste | lista | WER geral | termos | falsos positivos | trocas |
|---|---|---|---|---|---|
| sem reforço | — | 10.3 % | 48/116 | 0 | 0 |
| padrão do FluidAudio | certa | 6.8 % | 93/116 | 8 | 48 |
| padrão do FluidAudio | errada | 11.2 % | — | 14 | 14 |
| padrão do FluidAudio | grande | 10.1 % | 91/116 | 42 | 80 |
| peso 0, similaridade 0,70 (o "para ditado" do FluidAudio) | certa | 8.7 % | 71/116 | 5 | 26 |
| peso 0, similaridade 0,70 (o "para ditado" do FluidAudio) | errada | 10.8 % | — | 8 | 8 |
| peso 0, similaridade 0,70 (o "para ditado" do FluidAudio) | grande | 8.8 % | 70/116 | 3 | 23 |
| similaridade 0,65 | certa | 7.1 % | 85/116 | 7 | 40 |
| similaridade 0,65 | errada | 11.1 % | — | 12 | 12 |
| similaridade 0,65 | grande | 7.7 % | 82/116 | 9 | 39 |
| similaridade 0,75 | certa | 7.3 % | 84/116 | 7 | 39 |
| similaridade 0,75 | errada | 11.1 % | — | 12 | 12 |
| similaridade 0,75 | grande | 7.2 % | 81/116 | 0 | 29 |
| sem resgate acústico | certa | 6.6 % | 91/116 | 2 | 40 |
| sem resgate acústico | errada | 10.4 % | — | 2 | 2 |
| sem resgate acústico | grande | 10.1 % | 91/116 | 42 | 80 |
| termos curtos com menos peso | certa | 6.8 % | 93/116 | 7 | 47 |
| termos curtos com menos peso | errada | 11.0 % | — | 11 | 11 |
| termos curtos com menos peso | grande | 10.0 % | 91/116 | 40 | 78 |
| sem resgate, similaridade 0,65 | certa | 6.9 % | 82/116 | 0 | 30 |
| sem resgate, similaridade 0,65 | errada | 10.3 % | — | 0 | 0 |
| sem resgate, similaridade 0,65 | grande | 7.7 % | 82/116 | 9 | 39 |
| sem resgate, similaridade 0,70 | certa | 7.2 % | 81/116 | 0 | 29 |
| sem resgate, similaridade 0,70 | errada | 10.3 % | — | 0 | 0 |
| sem resgate, similaridade 0,70 | grande | 7.5 % | 81/116 | 3 | 32 |
| **sem resgate, similaridade 0,75 (escolhido)** | certa | 7.2 % | 81/116 | 0 | 29 |
| **sem resgate, similaridade 0,75 (escolhido)** | errada | 10.3 % | — | 0 | 0 |
| **sem resgate, similaridade 0,75 (escolhido)** | grande | 7.2 % | 81/116 | 0 | 29 |

## Decisão

**Ligado no Ultra, com o resgate acústico desligado e similaridade mínima de 0,75** (`ParakeetVocabulary`). A regra do ticket pede acertar mais termos sem piorar o WER geral em mais de 0,5 ponto. No Ultra: com a lista certa, o WER **cai** de 10,3% para 7,2% e os termos sobem de 48 para 81 de 116; com a lista errada, o WER não muda; com a lista grande, 7,2% e 81 de 116. **Nenhum falso positivo** em nenhum dos três casos.

Os outros ajustes:

- Os padrões do FluidAudio acertam mais termos (91 de 116), mas, com a lista grande, põem 42 nomes que ninguém disse ("revisão → Redis", "daquele → Samuel", "Na semana → Asana") e, com uma lista errada de 16 termos, pioram o WER em 0,9 ponto.
- Só desligar o resgate acústico resolve a lista pequena, mas não a grande: o resgate só roda em listas de até 10 termos.
- Só subir a similaridade para 0,75 resolve a grande, mas não a lista errada pequena (12 falsos positivos).
- As duas juntas resolvem os três casos.

O mesmo ajuste no v3 também passa (7,2% contra 9,7%, 84 de 116, 1 falso positivo na lista grande), mas o app **não** liga o reforço no v3: o CTC baixa junto com o Ultra, e quem só tem o v3 não o tem.

## Pelo caminho do app

O app não reforça a faixa inteira de uma vez: corta em janelas de 45 a 60 s (`ParakeetVocabulary.windows`), para a memória não crescer com a reunião. `RealParakeetTests.termsPassTheRule`, pelo `ParakeetTranscriber`, reproduz a prova:

| lista | WER geral | termos | falsos positivos |
|---|---|---|---|
| sem reforço | 10.3 % | 48/116 | 0 |
| certa | 7.2 % | 81/116 | 0 |
| errada | 10.3 % | — | 0 |
| grande | 7.2 % | 81/116 | 0 |

## Trocas aplicadas pelo ajuste escolhido

- roteiro/roteiro · 1voz: MET? → Meet
- roteiro/roteiro · 1voz-ruido: Maskdown → Markdown; MET? → Meet; org e → Orbe
- roteiro/roteiro · 3vozes: orb e → Orbe
- roteiro/roteiro · 3vozes-ruido: Maskdown → Markdown; pigma. → Figma
- nomes/nomes · termos-a: Thaís Vasconcelos → Thaís Vasconcellos; Xavier brota → Xavier Brotas; Ayasmin → Yasmin; Superbase. → Supabase; Renar Queroga → Rennan Queiroga
- nomes/nomes · termos-a-ruido: Supa base. → Supabase; Renan Queroga → Rennan Queiroga; Thaís das Concelos → Thaís Vasconcellos; fluide áudio → FluidAudio; Super base → Supabase
- nomes/nomes · termos-b: Supa base. → Supabase; supa-base → Supabase; Tais Vasconcelos → Thaís Vasconcellos; aponga, → Araponga; fluido de audio → FluidAudio
- nomes/nomes · termos-b-ruido: Supa base. → Supabase; Supa base → Supabase; Xavier Grotas → Xavier Brotas; fluide audio → FluidAudio; Taís Vasconcelos → Thaís Vasconcellos; Ayasmin → Yasmin; aponga, → Araponga
- roteiro/roteiro+70 · 1voz: MET? → Meet
- roteiro/roteiro+70 · 1voz-ruido: Maskdown → Markdown; MET? → Meet; org e → Orbe
- roteiro/roteiro+70 · 3vozes: orb e → Orbe
- roteiro/roteiro+70 · 3vozes-ruido: Maskdown → Markdown; pigma. → Figma
- nomes/nomes+70 · termos-a: Thaís Vasconcelos → Thaís Vasconcellos; Xavier brota → Xavier Brotas; Ayasmin → Yasmin; Superbase. → Supabase; Renar Queroga → Rennan Queiroga
- nomes/nomes+70 · termos-a-ruido: Supa base. → Supabase; Renan Queroga → Rennan Queiroga; Thaís das Concelos → Thaís Vasconcellos; fluide áudio → FluidAudio; Super base → Supabase
- nomes/nomes+70 · termos-b: Supa base. → Supabase; supa-base → Supabase; Tais Vasconcelos → Thaís Vasconcellos; aponga, → Araponga; fluido de audio → FluidAudio
- nomes/nomes+70 · termos-b-ruido: Supa base. → Supabase; Supa base → Supabase; Xavier Grotas → Xavier Brotas; fluide audio → FluidAudio; Taís Vasconcelos → Thaís Vasconcellos; Ayasmin → Yasmin; aponga, → Araponga
