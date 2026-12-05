# Ticket 38 · medições

**Decisão: não ligar.** Em pt-BR, o `SpeechTranscriber` (o motor da Apple do Timbro, por arquivo e ao vivo) devolveu o mesmo texto com e sem a lista no `AnalysisContext`. A lista não vai ao motor da Apple, e o app deixa de prometer isso.

## A API no SDK

Verificado no `Speech.swiftmodule` do SDK do macOS 27.2 (Xcode 27.2), em `arm64e-apple-macos.swiftinterface`:

- `final public class AnalysisContext: Sendable`, com `contextualStrings: [AnalysisContext.ContextualStringsTag: [String]]` (a etiqueta `.general`) e `userData`.
- `SpeechAnalyzer.context` e `SpeechAnalyzer.setContext(_:) async throws`, e os inicializadores com `analysisContext:` (arquivo e sequência de entrada).
- Os dois módulos, `SpeechTranscriber` e `DictationTranscriber`, entram no `SpeechAnalyzer`. A interface não diz qual deles usa o contexto: só a medida responde.
- Só o `DictationTranscriber` tem opção de vocabulário própria: `ContentHint.customizedLanguage(modelConfiguration:)`, que pede um modelo de linguagem preparado à parte. O Timbro não usa o `DictationTranscriber`.

## Método

- **Máquina:** Apple M5, 16 GB, macOS 27.2.1 (26B131), Xcode 27.2, build Debug do teste. Outras sessões mediam coisas pesadas ao mesmo tempo (carga média de 3,5 a 8 numa máquina de 10 núcleos): os tempos comparam as condições entre si, não são números absolutos.
- **Corpus:** o sintético do [ticket 36](../36/medicoes.md): `termos-a`, `termos-b`, `termos-c`, `t31-a` e `t31-b` (com nomes ditos), `limpo` e `numeros` (sem termos), nas duas faixas.
- **Listas:** de 0, 5, 30 e 100 termos. Em cada tamanho entram primeiro os termos ditos no clipe, depois os outros da lista dele (que ninguém diz ali) e nomes de enchimento (pessoas, empresas e produtos).
- **Caminhos:** por arquivo (`SpeechAnalyzer.setContext` antes de `analyzeSequence`) e ao vivo pelo caminho do app (`TrackRecorder` e `LiveTranscriber`, com o contexto no analisador).
- **Repetições:** as 8 condições intercaladas no mesmo processo, em ordem alternada, 3 vezes. O tempo é a soma das medianas por clipe.
- **Teste opcional:** `AppleTermsStudyTests`, com `TIMBRO_APPLE_TERMS_CORPUS=~/TimbroProvas/36`, `TIMBRO_APPLE_TERMS_OUT=<md>` e `TIMBRO_APPLE_TERMS_REPEATS=3`. A saída inteira, com a tabela por clipe, está em [saida-do-teste.md](saida-do-teste.md).

## Números

| caminho | lista | WER (todos) | WER limpo | termos ditos certos | os 5 da lista curta | termos que sobraram | tempo |
|---|---|---|---|---|---|---|---|
| arquivo | 0 | 30,7 % | 13,7 % | 10/115 | 4/48 | 0 | 10,4 s |
| arquivo | 5 | 30,7 % | 13,7 % | 10/115 | 4/48 | 0 | 10,3 s |
| arquivo | 30 | 30,7 % | 13,7 % | 10/115 | 4/48 | 0 | 10,1 s |
| arquivo | 100 | 30,7 % | 13,7 % | 10/115 | 4/48 | 0 | 9,9 s |
| ao vivo | 0 | 30,7 % | 13,7 % | 10/115 | 4/48 | 0 | 10,1 s |
| ao vivo | 5 | 30,7 % | 13,7 % | 10/115 | 4/48 | 0 | 10,1 s |
| ao vivo | 30 | 30,7 % | 13,7 % | 10/115 | 4/48 | 0 | 9,8 s |
| ao vivo | 100 | 30,7 % | 13,7 % | 10/115 | 4/48 | 0 | 10,3 s |

Nenhum texto mudou entre as repetições.

**O texto, letra por letra.** Para descartar que a medida só não visse a diferença, os cinco clipes com nomes foram transcritos de novo comparando o texto inteiro: sem lista, com a lista de 30 pelo `setContext` e com a lista de 30 dada na criação do analisador (`SpeechAnalyzer(inputAudioFile:…analysisContext:)`). Nas 8 faixas com fala (as outras 2 são os microfones calados do `t31`), os três textos saíram idênticos.

**O `DictationTranscriber` usa um pouco.** Só para saber se a API está viva neste Mac, com o modelo de ditado em pt-BR que já estava instalado (a medida não baixa nada), em `termos-a` e `termos-b`: sem lista, WER 61,5 % e 4 de 50 termos; com 30, WER 60,8 % e 6 de 50. Ele erra muito mais que o `SpeechTranscriber` nos mesmos clipes (35,9 % e 51,5 %) e não é uma troca possível.

## Decisão

O critério era ligar se os termos certos subissem e o WER do conjunto limpo não piorasse mais de 0,5 ponto. Os termos não subiram em nenhuma condição (10 de 115 em todas), então a lista não é passada ao motor da Apple. O app passa a dizer a verdade: só o Parakeet Ultra e a nuvem usam a lista para reconhecer. O **ouvido como** (ticket 37) e a organização pelo Claude seguem usando a lista com qualquer motor.

## Limites

- Voz sintética em pt-BR e um Mac só. Uma versão nova do macOS pode passar a usar o contexto: o teste opcional refaz a medida.
- O `customizedLanguage` do `DictationTranscriber` não foi medido: o motor dele não serve, pelo WER.
