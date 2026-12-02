# Evidências do ticket 23 · Motor Parakeet selecionável

O agente que fez o ticket não tem gravação de tela, nem acessibilidade, nem permissão de microfone, e **não baixa o modelo de verdade pelo botão** (o download de 469 MB é seu). A prova daqui tem quatro camadas:

1. testes na costura do TimbroKit (segmentação, barra de download, estado do modelo, motor congelado na sessão, fallback);
2. o Parakeet de verdade, com o modelo que a prova A2 deixou em cache, sobre as faixas sintéticas: o WER do app contra o do spike;
3. o Timbro de verdade (build Debug, `--fake-session`) percorrendo o fluxo, com a janela de Configurações, `UserDefaults`, `Session` e manifesto reais e o Parakeet **falso** (sem rede);
4. capturas da aba **Instruções**, desenhadas pelo próprio app.

## O WER do Parakeet no app, contra o do spike

`ParakeetTranscriber` (o código que o app usa) sobre as faixas sintéticas de `~/TimbroProvas/A2/sintetico/`, com o modelo de `~/Library/Application Support/FluidAudio/Models/parakeet-tdt-0.6b-v3`, a mesma referência e o mesmo normalizador do spike (copiado para o teste):

| Faixa | WER no app | WER do spike | S / D / I (app) |
|---|---|---|---|
| `1voz` | 4,7% | 4,7% | 6 / 0 / 2 |
| `1voz-ruido` | 2,4% | 2,4% | 3 / 0 / 1 |
| `3vozes` | 4,7% | 4,7% | 5 / 1 / 2 |
| `3vozes-ruido` | 7,7% | 7,7% | 9 / 2 / 2 |

(169 palavras de referência em cada uma.) Igual ao spike nas quatro: o app não perde nada ao segmentar (o texto é o das palavras, na ordem) nem ao rodar sem dica de idioma, como o spike. Os textos que o app produziu estão em [`wer-no-app/`](wer-no-app/), no formato que o `score` do `spikes/engines` lê (`<faixa>.parakeet-app.txt`), e o resumo em `wer-no-app/wer-no-app.txt`.

O teste é **opcional** (`RealParakeetTests`) e não roda no `make test`: precisa dos pesos e das faixas, que não vão para o git. Para repetir:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
TIMBRO_PARAKEET_MODELS="$HOME/Library/Application Support/FluidAudio/Models" \
TIMBRO_PARAKEET_AUDIO="$HOME/TimbroProvas/A2/sintetico" \
TIMBRO_PARAKEET_OUT=/tmp/wer-parakeet \
swift test --package-path Packages/TimbroKit --filter RealParakeetTests
```

Além do WER (tolerância de 2 pontos sobre o do spike), ele confere que os trechos vêm em ordem, dentro da faixa, com as palavras juntas dando o texto; que o `DocumentBuilder` monta um documento com eles; e que, sem o modelo na pasta, o transcritor falha como modelo ausente **sem baixar nada** nem criar a pasta. As 4 faixas levam cerca de 16 s em Debug, com o modelo sendo carregado a cada faixa.

## Capturas da aba Instruções

Em [`capturas/`](capturas/), 640 × 1150 px (escala 1), de `Timbro --render-settings docs/evidencias/23/capturas 1`, que monta a janela de verdade e a desenha fora da tela numa altura que mostra também **Licenças**. O bloco cita três itens: o Parakeet; a separação de vozes (pyannote Community-1, WeSpeaker e VBx da BUT Speech@FIT, CC-BY-4.0, completada na `main` em 02/12 pelo cartão do modelo do Hugging Face); e o FluidAudio, com o fastcluster. Cada captura tem o seu estado do modelo:

| Captura | Estado |
|---|---|
| `05-motor-sem-modelo.png` | Padrão: Apple em uso. O Parakeet mostra **Baixar (469 MB)** e o círculo esmaecido (não é escolhível). |
| `05b-motor-baixando.png` | Baixando, em 42%. |
| `05c-motor-falha-no-download.png` | O download falhou: a mensagem e **Tentar de novo**. |
| `05d-motor-baixado-apple-em-uso.png` | Baixado ("Baixado"); a Apple segue em uso. |
| `05e-motor-parakeet-escolhido.png` | Parakeet escolhido: **Idioma** e **Nomes e termos preferidos** esmaecem e dizem que "Vale só para o motor Apple". |
| `05f-motor-modelo-sumiu.png` | Parakeet escolhido e o modelo sumiu: o aviso em laranja, e a Apple marcada "Em uso". |
| `04-instrucoes.png`, `04b-instrucoes-preenchidas.png` | A aba como as outras capturas a mostram agora, com a escolha de motor e **Licenças**. |

Em [`fluxo-com-falsos/janela-real/`](fluxo-com-falsos/janela-real/) estão as mesmas telas tiradas da janela **aberta**, durante `verificar-fluxo.sh` (`A1` sem modelo, `A2` falha, `A3` baixando, `A5` Parakeet escolhido, `D0` modelo sumido), e `D1-painel-arquivo-salvo.png`, o painel de arquivo salvo com o aviso de que o texto saiu pela Apple.

As capturas foram feitas **sem acesso às pranchas do Figma** para a escolha de motor: ela segue a linguagem das outras abas (`SettingsComponents.swift`). O que for diferente do que você quiser é ajuste de medida e cor em `InstructionsTab.swift`.

## O fluxo no app, com o Parakeet falso

[`verificar-fluxo.sh`](verificar-fluxo.sh) e [`fluxo-com-falsos/resultado.txt`](fluxo-com-falsos/resultado.txt): 26 verificações, todas ok. O modelo do Parakeet e o transcritor são falsos (`DebugFakes.swift`, sem rede): o download são oito passos de 250 ms, e o transcritor escreve palavras diferentes das da Apple e registra o motor em `pedidos-ao-motor.jsonl`.

- **A · a escolha na janela.** O padrão é a Apple e o Parakeet não é escolhível sem o modelo; pedir o Parakeet assim é recusado e nada é guardado. **Baixar** falha, mostra a mensagem e deixa tentar de novo; na segunda tentativa baixa, com progresso (o Parakeet continua não escolhível enquanto baixa). Só depois do download a escolha vale na hora e fica no `UserDefaults`; reaberto, o app a encontra.
- **B · o Parakeet congela ao iniciar.** Parakeet escolhido, Apple escolhida no meio da gravação: o manifesto, o Markdown e o pedido ao motor são do Parakeet. [`B-sessao-parakeet.md`](fluxo-com-falsos/B-sessao-parakeet.md).
- **C · a Apple congela ao iniciar.** O contrário: Parakeet escolhido no meio, a sessão fica com a Apple. [`C-sessao-apple.md`](fluxo-com-falsos/C-sessao-apple.md).
- **D · o modelo some.** Com o Parakeet escolhido, a janela avisa; a gravação seguinte **não falha**: sai pela Apple, o painel de arquivo salvo diz "Sem o modelo do Parakeet, a Apple fez o texto." e o manifesto continua com o Parakeet (foi a escolha, e o modelo pode voltar). [`D-sessao-sem-modelo.md`](fluxo-com-falsos/D-sessao-sem-modelo.md).
- **E · `kill -9` e recuperação.** Gravação com o Parakeet, `kill -9`, o app reaberto com a **Apple** escolhida em Configurações: **Processar** usa o motor do manifesto (Parakeet). [`E-sessao-recuperada.md`](fluxo-com-falsos/E-sessao-recuperada.md).

## O que está nos testes

Em `Packages/TimbroKit/Tests/TimbroKitTests/`:

- `ParakeetSegmenterTests.swift`: fim de frase, pausa, teto de 30 s, as palavras juntas dão o texto, entrada vazia ou inválida, e o `DocumentBuilder` aceita os trechos (com e sem turnos de voz).
- `ParakeetInstallProgressTests.swift`: as quatro operações do download do FluidAudio viram uma barra só, que nunca recua.
- `ModelInstallationTests.swift`: o estado do modelo (faltando, baixando, falha, instalado), sem segundo download, **Tentar de novo**, e o disco conferido de novo sem interromper um download.
- `Settings/SessionEngineTests.swift`, **a costura do critério 3**: o motor congela ao iniciar nos dois sentidos, **Tentar novamente** e a recuperação usam o do manifesto, e o fallback (modelo ausente, ou Parakeet não configurado) transcreve de novo pela Apple, reinicia a barra, avisa e não falha; outra falha do Parakeet continua sendo falha.
- `Settings/SettingsModelTests.swift` e `LocalInstructionsTests.swift`: o Parakeet só é escolhível com o modelo, a escolha persiste, um manifesto de antes do motor existir (ou com um motor desconhecido) lê como Apple.
- `RealParakeetTests.swift`: o teste opcional acima.

`make-test.txt`, `make-lint.txt` e `make-build.txt` são a saída de `make test` (681 testes do `TimbroKit` em 84 suítes e 258 da extensão, mais o teste dos scripts do host), `make lint` e `make build`, todos com exit 0.

## Gravação real com os dois motores (02/12, na `main`)

Feita pelo orquestrador depois da integração, com o Timbro de verdade (build Debug, sem `--fake-session`), o Parakeet de verdade e a captura de verdade pelo ScreenCaptureKit. O tap padrão ainda espera a Gravação de Áudio do Sistema do Timbro. [`gravar-real.sh`](gravar-real.sh) toca a faixa sintética `3vozes` da prova A2 (77 s, três vozes) num Firefox de perfil descartável. Ele escolhe o motor na janela de Configurações, grava, encerra e mede o WER do `.md` contra `3vozes.txt` com o `score` de `spikes/engines`. O modelo do Parakeet foi copiado do cache da prova para `~/Library/Application Support/Timbro/Modelos/`, como diz a seção abaixo; nada foi baixado.

| Rodada | WER | S / D / I | Termos | Pronto depois de encerrar |
|---|---|---|---|---|
| Parakeet, 1ª (carrega o modelo) | 6,5% | 6 / 3 / 2 | 15 de 18 | 16 s |
| Parakeet, 2ª | 4,7% | 6 / 1 / 1 | 15 de 18 | 3 s |
| Apple | 14,8% | 6 / 19 / 0 | 12 de 18 | 3 s |
| *Spike, arquivo direto: Parakeet / Apple* | *4,7% / 17,2%* | | *15 / 11 de 18* | |

- O manifesto de cada sessão traz o motor escolhido (`instructions.engine`), com `captureMethod` `screenCaptureKit`, e nenhuma caiu na Apple por falta do modelo.
- Com a captura real no caminho, o resultado repete o da prova: a Apple omite falas inteiras das vozes secundárias (19 palavras apagadas), e o Parakeet erra só nomes como "Markdown", "Meet" e "Orbe".
- Os `.md` estão em [`gravacao-real/`](gravacao-real/) (voz sintética, sem reunião real). Todo o texto saiu como **Participante 1**, porque o modelo de vozes ainda não está na pasta do app. O primeiro download dele é seu (roteiro da manhã, item 5).

## O que não foi verificado

- **O download de verdade pelo botão.** Só com o instalador falso. O caminho real é `AsrModels.download(to:version:)` do FluidAudio, e a barra junta as quatro operações dele (`ParakeetInstallProgress`, testada com operações sintéticas, não com o download real). Como o modelo já foi copiado para a pasta do app, para conferir o botão tire a pasta antes (`mv ~/Library/Application\ Support/Timbro/Modelos/parakeet-tdt-0.6b-v3 ~/Desktop/`), reabra Configurações e clique **Baixar (469 MB)**: a barra deve só crescer, e o botão deve virar "Baixado".
- **Voz humana com o Parakeet.** A gravação real acima usa voz sintética, e o microfone não entra (fones com fio).
- **As faixas reais da call.** O padrão continua a Apple até elas decidirem. A ficha do modelo diz que o português do treino é sobretudo o de Portugal, e isso só se mede com pt-BR real.

## Para você usar o Parakeet agora

O app instala o modelo na própria pasta (`~/Library/Application Support/Timbro/Modelos/parakeet-tdt-0.6b-v3`), **não** na do spike. Para não baixar 469 MB de novo, copie o que a prova A2 já baixou **antes de abrir Configurações** (ou depois, e reabra a janela):

```bash
mkdir -p ~/Library/Application\ Support/Timbro/Modelos
cp -R ~/Library/Application\ Support/FluidAudio/Models/parakeet-tdt-0.6b-v3 ~/Library/Application\ Support/Timbro/Modelos/
```

Com a pasta no lugar, a janela mostra "Baixado" e o Parakeet fica escolhível. Sem a cópia, **Baixar (469 MB)** faz o download (é a única vez que o Timbro fala com a rede por causa do Parakeet).
