# 38 · Termos preferidos no motor da Apple

**Status:** feito.

Contexto: [especificação](../ESPECIFICACAO.md) (seção 7) · [ticket 28](28-transcricao-durante-a-gravacao.md) · [ticket 31](31-parakeet-ultra-com-termos-preferidos.md) · [ticket 36](36-avaliacao-de-transcricao.md) · [ticket 37](37-ouvido-como.md) · [backlog](../BACKLOG.md)

**Por quê.** A Apple é o motor padrão e o único que transcreve ao vivo, mas o app não lhe passa os **Nomes e termos preferidos**: o `AppleSpeechTranscriber` recebe a lista e a ignora, e a seção **Transcrição** diz que o motor deve preferi-los. O SDK do macOS 26 tem onde pôr a lista (`AnalysisContext.contextualStrings`, `SpeechAnalyzer.setContext`), mas não diz se o `SpeechTranscriber` a usa, ou só o `DictationTranscriber`.

**O que entrega.** A resposta medida: com a lista, a Apple acerta mais nomes, sem piorar o resto? Se sim, a lista chega ao motor da Apple, por arquivo e ao vivo. Se não, o app diz a verdade sobre quem usa a lista, e a medida fica registrada.

## Desenho

- **Medir antes**, no corpus do ticket 36: Apple por arquivo e ao vivo, sem lista e com listas de 5, 30 e 100 termos (os ditos, os que ninguém diz e nomes de enchimento), as condições intercaladas no mesmo processo, três vezes. Termos certos, termos que entraram sem ter sido ditos, WER e tempo.
- **Critério:** liga se os termos certos subirem e o WER do conjunto limpo não piorar mais de 0,5 ponto absoluto.
- **Se ligar:** o contexto vai no `SpeechAnalyzer` do arquivo e no ao vivo, com a mesma lista congelada no manifesto; `termsReachEngine` passa a valer para a Apple de verdade, a nota da seção **Transcrição** diz isso e o `pedidos-ao-motor.jsonl` do modo falso mostra o `vocabulary` também da Apple.
- **Se não ligar:** a nota da seção **Transcrição** deixa de prometer a lista à Apple (que continua valendo para o Ultra, para a nuvem e para o "ouvido como").

**Bloqueado por.** 36 (feito). **Trilha 2 · AFK · 0,5 dia.** **Toca:** `TimbroKit/Processing` (os comentários do motor), `SettingsModel` (a nota e `termsReachEngine`), a seção **Transcrição** das Configurações e o seu gancho de depuração, o roteiro do ticket 37, a especificação, o AGENTS.md e a evidência.

## Resultado

**Não ligado.** Com 0, 5, 30 e 100 termos, por arquivo e ao vivo, o `SpeechTranscriber` devolveu o mesmo texto: 10 de 115 termos certos e WER de 30,7% (13,7% no conjunto limpo) em todas as condições, sem termo que sobrasse. O `DictationTranscriber`, que reage um pouco à lista, erra muito mais (61% de WER) e não serve de troca. O app deixou de prometer a lista à Apple:

- o cartão **Apple** diz "Já vem no Mac. Segue o idioma escolhido.";
- a nota sob **Nomes e termos preferidos** diz quem não usa a lista (o motor da Apple ou o v3) e quem usa (o Ultra, ou a nuvem quando ligada);
- `termsReachEngine` só vale com o Parakeet Ultra;
- o campo não esmaece mais: desde o ticket 37, o **ouvido como** vale em qualquer motor.

## Critérios de aceite

- [x] A API do SDK está verificada e registrada.
- [x] A Apple foi medida sem lista e com listas de 5, 30 e 100 termos, por arquivo e ao vivo: termos certos, falsos positivos, WER e tempo.
- [x] A decisão segue o critério e está registrada.
- [x] A seção **Transcrição** e o `dump-state` dizem a verdade sobre quem usa a lista; o modo falso segue anotando o que a `Session` entrega ao motor.
- [x] `make test` e `make lint` passam.

## Evidência

`docs/evidencias/38/`: [medicoes.md](../evidencias/38/medicoes.md) (método, números e decisão), `saida-do-teste.md` (a tabela por clipe), o roteiro do ticket 37 rodado neste build (`fluxo-do-37-no-38.txt`) e a seção **Transcrição** numa cópia isolada do app (`transcricao-na-copia.png` e a árvore de acessibilidade). A medida se refaz com o teste opcional `AppleTermsStudyTests`. Nenhum áudio no git, nenhuma reunião real.

**Não verificado:** voz humana e reuniões de verdade, e outra versão do macOS.
