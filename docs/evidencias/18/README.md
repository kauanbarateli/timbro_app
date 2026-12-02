# Evidências do ticket 18 · Configurações: Arquivos, Instruções e Integrações

O agente que fez o ticket não tem gravação de tela nem acessibilidade e não aceita diálogos do macOS pelo Kauan. A prova daqui tem três camadas:

1. testes na costura do TimbroKit: preferências, instruções congeladas no manifesto, instalador da ponte, **Abrir ao iniciar sessão**;
2. o Timbro de verdade (build Debug, `--fake-session`) percorrendo o fluxo, com a janela de Configurações, `UserDefaults` e `Session` reais;
3. capturas das cinco abas, nos temas claro e escuro, desenhadas pelo próprio app.

Em 02/12 o Kauan decidiu duas coisas que mudaram a entrega original: a janela segue a aparência do macOS, e o app abre ao iniciar sessão, ligado por padrão e com um interruptor. As duas estão descritas abaixo.

**O que ainda é seu:**

- Aprovar as capturas, nos dois temas (último critério do ticket). As cores do tema claro vêm das pranchas exportadas em PNG (`Timbro - Documentação visual/visuais/`, 04 a 07); as pranchas não foram comparadas no Figma. Diferença de cor ou medida se ajusta em `App/Sources/Timbro/Settings/SettingsComponents.swift`.
- Confirmar duas escolhas: a faixa de abas continua escura também no tema claro, como nas pranchas, e a aba nova, **Geral**, vem antes das abas das pranchas.
- Experimentar **Abrir ao iniciar sessão** no Timbro instalado ([o que falta ver](#abrir-ao-iniciar-sessão)).

Para ver a janela de verdade: `make run`, depois ⌘, ou o botão de ajustes do painel.

## Capturas das abas, nos dois temas

Em [`abas/claro/`](abas/claro/) e [`abas/escuro/`](abas/escuro/), 1280 × 1240 px (a janela mede 640 × 620 pt, escala 2). Vêm de `Timbro --fake-session --render-settings <pasta>`, que monta a janela de verdade (controles do AppKit incluídos), a desenha fora da tela com dados de exemplo e uma pasta pessoal descartável para a ponte, e grava 25 PNGs em `<pasta>/claro` e 25 em `<pasta>/escuro`. Aqui ficam 15 de cada tema. Use sempre o `--fake-session`: sem ele, o app que desenha retoma as sessões de verdade.

| Aba | Capturas (as mesmas nos dois temas) |
|---|---|
| Geral | `00-geral.png` (ligado), `00c-geral-bloqueado-pelo-macos.png`, `00d-geral-recusado.png` e `00e-geral-build-de-desenvolvimento.png`. |
| Aparência | `01-aparencia-round.png`, `01b-aparencia-orbe-gravando.png` e `01c-aparencia-timbro-em-uso-pilula-marcada.png`. |
| Arquivos | `02-arquivos.png` (pasta padrão, **Manter áudio** desligado) e `02b-arquivos-pasta-escolhida.png` (pasta escolhida, **Usar a padrão** ativo, **Manter áudio** ligado). A prévia é o Markdown de uma reunião de exemplo, e muda com as Instruções. |
| Integrações | `03-integracoes-sem-ponte.png`, `03b-integracoes-instalada-e-vinculada.png` e `03c-integracoes-com-falha.png` (executável apagado: o **Testar** mostra o que falhou; o caminho temporário muda a cada geração). Local ativo, API e Harness "em breve". |
| Instruções | `04-instrucoes.png` (padrões), `04b-instrucoes-preenchidas.png` (nome, termos, sem horário) e `05b-motor-baixando.png`. As demais telas do motor estão em [`../23/`](../23/). |

Duas ressalvas das capturas: o interruptor ligado aparece cinza porque a janela não está ativa (numa janela ativa a cor é grafite no claro e verde no escuro; isso não foi conferido, então vale olhar ao abrir a janela de verdade), e os botões do semáforo não entram (só o conteúdo da janela, que ocupa também a barra de título; a faixa de abas deixa uma linha para eles).

As imagens em [`fluxo-com-falsos/janela-real/`](fluxo-com-falsos/janela-real/) e [`ponte-real/`](ponte-real/) são da entrega original: janela só escura e quatro abas. O `verificar-fluxo.sh` foi rodado de novo depois das mudanças de 02/12 e passou nas 16 verificações; os arquivos guardados continuam os da entrega. O `verificar-ponte.sh` não foi rodado de novo, porque troca o host instalado desta máquina.

## A janela segue a aparência do macOS

- Cada cor de `SettingsStyle` é um par claro/escuro (`Color.adaptive`), resolvido na hora de desenhar: a janela troca de tema sem ser recriada. O claro foi medido nas pranchas exportadas; o escuro é o de antes, na linguagem do painel.
- A faixa de abas e as prévias (**Prévia na tela** e **Exemplo de arquivo**) são escuras nos dois temas, como nas pranchas 04 e 06.
- Na Aparência, a faixa clara atrás dos ícones dos cartões (ticket 17) ficou só no tema escuro, onde o ícone grafite precisa de contraste. No claro o cartão branco basta.
- O grupo **Tema** deixou de dizer "só o escuro": mostra **Automático** e qual aparência está valendo. Não há escolha própria no Timbro.
- O painel e o ícone flutuante continuam escuros.
- Só as cores mudaram. A disposição continua a da entrega original, e as pranchas desenham outra em alguns pontos (a 07, por exemplo, tem um painel lateral e os formulários de Harness e API).

## Abrir ao iniciar sessão

O interruptor fica em Configurações › **Geral**, guardado em `general.openAtLogin` (ligado por padrão), e usa o `SMAppService.mainApp` do macOS.

- Só o Timbro que roda de `/Applications` (o do `make install`) mexe no macOS. O build de desenvolvimento tem o mesmo identificador e as mesmas preferências: nele o interruptor fica parado, com a explicação, e nada é registrado, removido ou gravado.
- No primeiro uso do instalado, a escolha vai ao sistema uma vez (`general.openAtLoginApplied`). Se o macOS recusar, o app tenta de novo na abertura seguinte.
- Depois disso vale o que está no macOS: quem tira o Timbro em Ajustes do Sistema vê o interruptor desligado, e o app não se registra de novo por conta própria.
- Se o macOS bloquear, o interruptor fica ligado, com o aviso e **Abrir Ajustes do Mac**. Se recusar o pedido, a janela diz o motivo.

Como foi verificado, sempre com um registrador falso (**nada chegou ao macOS**):

- `Settings/LoginItemSettingTests.swift`, 11 testes da regra acima, e os padrões e a persistência em `Settings/PreferencesTests.swift`.
- [`verificar-inicio-e-tema.sh`](verificar-inicio-e-tema.sh), no app de verdade com `--fake-session --preferences-suite`: 22 verificações em [`inicio-e-tema/resultado.txt`](inicio-e-tema/resultado.txt) (primeiro uso, desligar e reabrir, remoção pelo macOS, bloqueio, recusa, janela no tema claro e no escuro, nomes para o VoiceOver). As capturas da janela aberta estão em [`inicio-e-tema/janela-real/`](inicio-e-tema/janela-real/).

O que **não** foi verificado, e só dá para ver no Timbro do `make install`, que é do Kauan: o registro de verdade (a notificação do macOS e o Timbro nos itens de início de sessão), o app abrindo depois de reiniciar a sessão, desligar e remover pela lista do macOS, e o que acontece com o registro ao reinstalar. O `make uninstall` não remove o registro: desligue o interruptor antes. O passo a passo está no [roteiro](../../ROTEIRO-DA-MANHA.md).

Também não foi conferida a troca de aparência do macOS com a janela aberta: o teste força o claro e o escuro pelo gancho `settings appearance` e confere que, sem forçar, a janela segue o sistema.

## O que está aqui

| Arquivo | O que prova |
|---|---|
| [`verificar-fluxo.sh`](verificar-fluxo.sh) e [`fluxo-com-falsos/resultado.txt`](fluxo-com-falsos/resultado.txt) | O app de verdade, 16 verificações. **A:** muda tudo pela janela, confere o `UserDefaults`, fecha o app e abre de novo. **B:** com **Manter áudio** ligado, muda nome, termos e formato **no meio da gravação** e confere que o Markdown, o manifesto e o pedido ao motor usam os do início, que o arquivo vai para a pasta escolhida e que a pasta da sessão fica. **C:** a gravação seguinte lê tudo de novo (outra pasta, outro nome, com horário, **Manter áudio** desligado: a pasta da sessão some). |
| `fluxo-com-falsos/sessao1.md`, `sessao2.md`, `*-manifesto.json`, `pedidos-ao-motor.jsonl` | As saídas dessas duas gravações. O `.md` e o manifesto da primeira têm "Kauan" e nenhum horário, a segunda "Outro" com horário; o `pedidos-ao-motor.jsonl` mostra o idioma e o vocabulário que a sessão deu ao motor em cada faixa. Tudo sintético. |
| [`verificar-ponte.sh`](verificar-ponte.sh) e [`ponte-real/resultado.txt`](ponte-real/resultado.txt) | **Remover**, **Testar** e **Instalar ponte** da janela, apertados de verdade no host instalado desta máquina, 15 verificações. As imagens `1-sem-ponte.png` e `4-instalada-e-testada.png` são a janela aberta nesses momentos. |
| [`ponte-real/e2e.md`](ponte-real/e2e.md) e `e2e-run.log` | O e2e da ponte (`node App/Scripts/e2e/run-ponte.mjs`, do ticket 11/13) rodado **depois** de o host ser instalado pelo botão da janela: 64 de 64 verificações, com a extensão real num Firefox de perfil novo. |
| [`verificar-inicio-e-tema.sh`](verificar-inicio-e-tema.sh) e [`inicio-e-tema/`](inicio-e-tema/) | **Abrir ao iniciar sessão** e o tema, no app de verdade com o registrador falso, 22 verificações, os `dump-state` de cada passo e as capturas da janela aberta. |
| `make-test.txt`, `make-lint.txt`, `make-build.txt` | Saída de `make test` (700 testes do `TimbroKit`, 258 da extensão e o teste dos scripts do host), `make lint` e `make build` depois das mudanças de 02/12, todos com exit 0. |

Os testes em si, em `Packages/TimbroKit/Tests/TimbroKitTests/`:

- `Settings/LocalInstructionsTests.swift`: padrões, vocabulário (limpeza, repetição, limites), quebra do campo de termos em termos, leitura de instruções gravadas antes de um campo existir.
- `Settings/PreferencesTests.swift` e `SettingsModelTests.swift`: cada preferência persiste e volta igual em outra instância; valor corrompido vira o padrão; mudar na janela grava na hora.
- `Settings/LoginItemSettingTests.swift`: a regra do **Abrir ao iniciar sessão**, com um registrador falso.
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

- **O seletor do método de captura** (`capture.method`, tap ou ScreenCaptureKit) não tem controle na janela. Continua em `defaults write com.kauanbarateli.timbro capture.method screenCaptureKit`.
- **Manter áudio** está na aba Arquivos, mas só o interruptor e a leitura da preferência são deste ticket. A retenção (e os 7 dias das sessões pendentes) é do 08; hoje a `Session` já apaga ou guarda a pasta ao dispensar, conforme a preferência (testado).
- **Idioma:** a lista traz só os idiomas que o `SpeechTranscriber` da Apple aceita neste Mac, e o motor recebe o idioma escolhido. O vocabulário vai ao motor pela interface `Transcriber`, e o motor de hoje ainda não o usa (a especificação diz "quando ele aceitar").
- **Formato:** só o horário em cada fala liga e desliga. A especificação não define mais opções; o campo `format` do manifesto cresce com elas.
