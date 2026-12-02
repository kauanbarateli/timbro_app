# Evidências do ticket 18 · Configurações: Arquivos, Instruções e Integrações

O agente que fez o ticket não tem gravação de tela nem acessibilidade e não aceita diálogos do macOS pelo Kauan. A prova daqui tem três camadas:

1. testes na costura do TimbroKit: preferências, instruções congeladas no manifesto, instalador da ponte;
2. o Timbro de verdade (build Debug, `--fake-session`) percorrendo o fluxo, com a janela de Configurações, `UserDefaults` e `Session` reais;
3. capturas das quatro abas, desenhadas pelo próprio app.

**O que ainda é seu:** aprovar as capturas das quatro abas (último critério do ticket). Elas foram feitas **sem acesso às pranchas 04 a 07 do Figma** (o agente não tem as ferramentas do Figma). A janela segue a linguagem do painel (fundo `#151515`, chips `#222222`, texto secundário `#A6A6A6`), e o que for diferente do quadro é ajuste de cor e medida em `App/Sources/Timbro/Settings/SettingsComponents.swift`. Para ver a janela de verdade: `make run`, depois ⌘, ou o botão de ajustes do painel.

## Capturas das quatro abas

Em [`abas/`](abas/), 1280 × 1240 px (a janela mede 640 × 620 pt, escala 2). Vêm de `Timbro --render-settings docs/evidencias/18/abas`, que monta a janela de verdade (controles do AppKit incluídos) e a desenha fora da tela, com dados de exemplo e uma pasta pessoal descartável para a ponte.

| Aba | Captura |
|---|---|
| Aparência | `01-aparencia.png`. Só o tema escuro, ativo. É o ponto de entrada das opções de aparência que vierem depois (ticket 17). |
| Arquivos | `02-arquivos.png` (pasta padrão, **Manter áudio** desligado) e `02b-arquivos-pasta-escolhida.png` (pasta escolhida, **Usar a padrão** ativo, **Manter áudio** ligado). A prévia é o Markdown de uma reunião de exemplo, e muda com as Instruções. |
| Integrações | `03-integracoes-sem-ponte.png`, `03b-integracoes-instalada-e-vinculada.png` e `03c-integracoes-com-falha.png` (executável apagado: o **Testar** mostra o que falhou). Local ativo, API e Harness "em breve". |
| Instruções | `04-instrucoes.png` (padrões) e `04b-instrucoes-preenchidas.png` (nome, termos, sem horário). |

Em [`fluxo-com-falsos/janela-real/`](fluxo-com-falsos/janela-real/) estão as mesmas quatro abas tiradas da janela **aberta** pelo gancho `settings open`, com as preferências mudadas por ela, durante `verificar-fluxo.sh`.

Duas ressalvas das capturas: o interruptor ligado aparece cinza porque a janela não está ativa (a cor de destaque é verde; não deu para conferir isso numa janela ativa, então vale olhar ao abrir a janela de verdade), e os botões do semáforo não entram (só o conteúdo da janela, que ocupa também a barra de título).

## O que está aqui

| Arquivo | O que prova |
|---|---|
| [`verificar-fluxo.sh`](verificar-fluxo.sh) e [`fluxo-com-falsos/resultado.txt`](fluxo-com-falsos/resultado.txt) | O app de verdade, 16 verificações. **A:** muda tudo pela janela, confere o `UserDefaults`, fecha o app e abre de novo. **B:** com **Manter áudio** ligado, muda nome, termos e formato **no meio da gravação** e confere que o Markdown, o manifesto e o pedido ao motor usam os do início, que o arquivo vai para a pasta escolhida e que a pasta da sessão fica. **C:** a gravação seguinte lê tudo de novo (outra pasta, outro nome, com horário, **Manter áudio** desligado: a pasta da sessão some). |
| `fluxo-com-falsos/sessao1.md`, `sessao2.md`, `*-manifesto.json`, `pedidos-ao-motor.jsonl` | As saídas dessas duas gravações. O `.md` e o manifesto da primeira têm "Kauan" e nenhum horário, a segunda "Outro" com horário; o `pedidos-ao-motor.jsonl` mostra o idioma e o vocabulário que a sessão deu ao motor em cada faixa. Tudo sintético. |
| [`verificar-ponte.sh`](verificar-ponte.sh) e [`ponte-real/resultado.txt`](ponte-real/resultado.txt) | **Remover**, **Testar** e **Instalar ponte** da janela, apertados de verdade no host instalado desta máquina, 15 verificações. As imagens `1-sem-ponte.png` e `4-instalada-e-testada.png` são a janela aberta nesses momentos. |
| [`ponte-real/e2e.md`](ponte-real/e2e.md) e `e2e-run.log` | O e2e da ponte (`node App/Scripts/e2e/run-ponte.mjs`, do ticket 11/13) rodado **depois** de o host ser instalado pelo botão da janela: 64 de 64 verificações, com a extensão real num Firefox de perfil novo. |
| `make-test.txt`, `make-lint.txt`, `make-build.txt` | Saída de `make test` (368 testes do `TimbroKit`, 246 da extensão e o teste dos scripts do host), `make lint` e `make build`, todos com exit 0. |

Os testes em si, em `Packages/TimbroKit/Tests/TimbroKitTests/`:

- `Settings/LocalInstructionsTests.swift`: padrões, vocabulário (limpeza, repetição, limites), quebra do campo de termos em termos, leitura de instruções gravadas antes de um campo existir.
- `Settings/PreferencesTests.swift` e `SettingsModelTests.swift`: cada preferência persiste e volta igual em outra instância; valor corrompido vira o padrão; mudar na janela grava na hora.
- `Settings/SessionInstructionsTests.swift`, **a costura do critério 2**: as instruções são congeladas ao iniciar (inclusive uma mudança no meio da gravação), a sessão seguinte lê de novo, **Tentar novamente** depois de uma falha usa a cópia congelada, um manifesto antigo (sem `instructions`) continua legível, a pasta de destino é lida a cada exportação e **Manter áudio** é lido ao dispensar.
- `Bridge/BridgeInstallerTests.swift`: instalar copia o executável para `~/Library/Application Support/Timbro/bin/` e grava o manifesto, em `/Applications` aponta para o executável do próprio app, reinstalar conserta, recusa manifesto de outra origem e ponte que já funciona em outro lugar, remover só apaga o que é do Timbro, e as variantes do **Testar**.
- `Bridge/LinkConnectionTests.swift`: o estado "extensão conectada" do Vínculo, com e sem aba vinculada.
- `Export/*` e `Golden/previa-padrao.md`, `previa-com-nome-sem-horario.md`: a prévia da janela é o mesmo Markdown que o exportador grava.

## A ponte, de dentro do app

O bloco **Extensão do navegador** faz o que `make install-host` faz (especificação, 8.7), pelos botões:

- **Instalar ponte**: com o app fora de `/Applications`, copia o `timbro-bridge` para `~/Library/Application Support/Timbro/bin/` (por um arquivo temporário, sem deixar o executável pela metade) e grava o manifesto `com.kauanbarateli.timbro.json` apontando para lá. O executável nunca fica em Mesa, Documentos ou Downloads, onde o macOS segura o processo do Firefox (Prova B). Recusa sobrescrever um manifesto que não é do Timbro e uma ponte do Timbro que já funciona em outro lugar.
- **Testar**: confere o manifesto, o executável e o socket do app. Não abre o Firefox nem fala com a extensão.
- **Remover**: apaga só o manifesto do Timbro e a cópia do executável. Não toca em manifesto de outra origem, nem em sessões.

Para exercitar esses botões de verdade sem a mão do Kauan, `verificar-ponte.sh` os aperta pelo gancho `settings bridge-*` no app Debug e **troca o host instalado desta máquina**: remove, testa, instala, testa, reinstala. No fim o host fica instalado.

Resultado da última execução (`ponte-real/resultado.txt`): o manifesto de antes já era do Timbro e apontava para a cópia; **Remover** apagou manifesto e cópia (e a janela passou a "Não instalada"); **Testar** sem ponte reprovou o manifesto e o executável e aprovou o socket; **Instalar ponte** gravou um manifesto igual ao do `make install-host` (nome, descrição "Ponte do Timbro", `stdio`, `timbro@kauanbarateli`) e uma cópia idêntica ao `timbro-bridge` do app, fora de Mesa, Documentos e Downloads; **Testar** passou nos três itens; instalar de novo não quebrou nada nem deixou arquivo temporário. O host ficou instalado, e o e2e da ponte passou em seguida.

O que **não** foi exercitado de verdade nesta máquina: a recusa de um manifesto de outra origem e de uma ponte que já funciona em outro lugar (`/Applications`). Ambas estão em `BridgeInstallerTests`, numa pasta pessoal descartável, para não mexer no host do Kauan.

## Limites desta entrega

- **O seletor do método de captura** (`capture.method`, tap ou ScreenCaptureKit) não tem controle na janela: sem acesso às pranchas, não sei se elas o têm. Continua em `defaults write com.kauanbarateli.timbro capture.method screenCaptureKit`.
- **Manter áudio** está na aba Arquivos, mas só o interruptor e a leitura da preferência são deste ticket. A retenção (e os 7 dias das sessões pendentes) é do 08; hoje a `Session` já apaga ou guarda a pasta ao dispensar, conforme a preferência (testado).
- **Idioma:** a lista traz só os idiomas que o `SpeechTranscriber` da Apple aceita neste Mac, e o motor recebe o idioma escolhido. O vocabulário vai ao motor pela interface `Transcriber`, e o motor de hoje ainda não o usa (a especificação diz "quando ele aceitar").
- **Formato:** só o horário em cada fala liga e desliga. A especificação não define mais opções; o campo `format` do manifesto cresce com elas.
