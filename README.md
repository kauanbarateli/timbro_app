# Timbro

App pessoal para macOS que grava reuniões a partir de um ícone flutuante, separa a sua voz do áudio remoto e salva a transcrição em Markdown no Mac. Uma extensão do Firefox, do Chrome ou do Chromium lê sinais do Google Meet para sugerir os nomes de quem falou.

**Estado em 03/12/2026.** 24 dos 25 tickets estão integrados na `main`; falta o piloto real, que depende de uma call. O que foi construído, o que falta e as melhorias mapeadas estão em [Estado do projeto](docs/ESTADO-DO-PROJETO.md). As seções de diagnóstico e handoff abaixo registram o ponto de partida, em 01/12/2026.

## Instalar em outro Mac

Outra pessoa instala o Timbro pela **página de download**, a pasta [`site/`](site/) publicada na Vercel a partir deste repositório (D20). Ela entrega o app (`Timbro.zip`) e a extensão do Firefox (XPI assinado pela AMO, sem listagem), com os passos; a do Chrome e do Chromium sai no `Timbro-Chrome.zip`. Precisa de um Mac com Apple Silicon e macOS 26 ou mais novo.

- O app não é notarizado: na primeira abertura, o macOS bloqueia, e a liberação é em Ajustes do Sistema › Privacidade e Segurança › **Abrir mesmo assim**. A cada versão nova, ele pede as permissões de novo.
- Mova o `Timbro.app` para **Aplicativos** antes de instalar a ponte em **Configurações › Integrações**.
- **Organizar com o Claude** vem desligado: nenhum texto de reunião sai do Mac sem a pessoa ligar. Quem não usa o Claude Code pode organizar com uma **chave da API da Anthropic**, em **Configurações › Arquivos**: a chave fica no Keychain, sai só o texto (o áudio fica no Mac) e o uso é cobrado na conta da API.
- **No Chrome ou no Chromium:** descompacte o `Timbro-Chrome.zip` numa pasta que fique (o navegador lê dela), abra `chrome://extensions`, ligue **Modo do desenvolvedor**, clique em **Carregar sem compactação** e escolha a pasta. O ID tem de ser `iheikmjgdpnljaikoanlfnlngmmhdglk`. Instale a ponte em **Configurações › Integrações** (de novo, se o navegador veio depois) e recarregue as abas do Meet. Detalhes em [Extension/README.md](Extension/README.md).

Para publicar uma versão nova: `make ext-sign` quando a extensão mudar de versão (é do Kauan, com as chaves da AMO no ambiente), depois `make release` (que também gera o zip do Chrome), e os arquivos de `site/downloads/` vão no commit.

## Documentos

| Documento | Conteúdo |
|---|---|
| [Estado do projeto](docs/ESTADO-DO-PROJETO.md) | O que foi construído, situação de cada ticket, decisões, números medidos, o que é do Kauan, o que não foi verificado e melhorias mapeadas. |
| [Especificação](docs/ESPECIFICACAO.md) | Recorte do piloto, histórias de uso, módulos, ciclo da sessão, contrato da ponte, atribuição de nomes, formato do Markdown, relação com os quadros e critérios de aceite. |
| [Provas técnicas](docs/PROVAS.md) | Roteiros das provas de captura, de motor local e de identificação, com métricas e decisão após cada resultado. |
| [Backlog e cronograma](docs/BACKLOG.md) | 25 tickets em fatias verticais, dependências, caminho crítico e trilhas paralelas para o Maestri. |
| [Glossário](CONTEXT.md) | Termos do domínio e seus nomes no código. |
| [Regras para agentes](AGENTS.md) | Como os agentes trabalham neste repositório. |
| Planejamento original | [Plano de execução](TIMBRO-PLANEJAMENTO-DE-EXECUCAO.md) · [Documentação visual](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/DOCUMENTACAO.md) · [Pesquisa de referências](pesquisa-app-transcricao-reunioes-mac.md) |

## Diagnóstico

### Fontes lidas

O plano de execução, a documentação visual com o catálogo de 39 telas, a pesquisa de apps de referência, o prompt da frente técnica e as pranchas 02, 03 e 07. As demais pranchas foram consultadas pelo catálogo e pelos links do Figma.

### Ambiente verificado

| Item | Situação |
|---|---|
| Mac | Apple M5, 16 GB de memória, 337 GB livres. |
| macOS | 27.2.1 (26B131). |
| Xcode | 27.2 em `/Applications/Xcode.app`, Swift 6.4.2. O `xcode-select` aponta para as Command Line Tools. Os agentes usam `DEVELOPER_DIR`. Para corrigir de vez, rode você mesmo `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`. |
| Navegadores | Firefox 161.0. Chrome e Chromium não estão instalados. |
| WhatsApp | 26.46.74. |
| Ferramentas | Node 26.13.0, npm, pnpm e Homebrew. Faltam XcodeGen e `web-ext`, que entram no ticket 01. |
| Assinatura | Nenhuma identidade de assinatura no Keychain. |
| Repositório | Esta pasta fica dentro do repositório `Segundo-Cerebro`, onde aparece como não rastreada. Ela passa a ser um repositório próprio, com remote `git@github-pessoal:kauanbarateli/timbro_app.git`, acessível e vazio. |

### Decisões já tomadas

- App macOS com ícone flutuante, captura do microfone e do áudio remoto em faixas separadas e Markdown local.
- Primeira integração: Meet no Firefox. Chrome e Chromium depois. A extensão só ajuda a sugerir nomes. Gravação, transcrição e revisão ficam no app.
- O piloto funciona no Meet e grava e revisa manualmente no WhatsApp. Identificação incerta usa **Participante N**.
- Local é o modo padrão. API e Harness são configuráveis. Identidade monocromática, cinco estilos de ícone, quatro abas de configuração e estados do protótipo preservados.

### Simplificações por ser um app pessoal

Sem notarização, lojas, Developer ID nem App Sandbox. Modo Local apenas no piloto. Ícone Redondo no piloto e os outros quatro logo depois. Telas novas feitas direto em código e aprovadas por captura de tela. Chrome, Chromium, API e Harness depois do piloto. Detalhes no registro de decisões da [especificação](docs/ESPECIFICACAO.md#14-registro-de-decisões).

### Hipóteses que exigem teste

| # | Hipótese | Prova |
|---|---|---|
| H1 | O tap de processo do Core Audio captura o áudio do Meet no Firefox, possivelmente só o processo da aba do Meet. | A |
| H2 | As faixas ficam alinhadas com erro de até 100 ms, com pausas e em 15 min ou mais. | A |
| H3 | Algum motor local transcreve pt-BR com WER de até 15% e fator de tempo real de até 0,3 no M5. O Apple SpeechTranscriber pode ter pt-BR. | A2 |
| H4 | O FluidAudio separa 3 vozes da faixa remota mista do Meet. | A2 |
| H5 | O DOM do Meet expõe orador em destaque ou legenda com nome, legíveis pela extensão, com atraso de até 2 s. | B |
| H6 | Native Messaging no Firefox 161 funciona com host Swift e mantém o background vivo durante a call. | B |
| H7 | O vazamento do alto-falante no microfone é tratável com fones ou deduplicação. | A |

## Handoff de execução

### Recorte do piloto

Gravar um Meet real no Firefox com 3 pessoas, microfone e áudio remoto separados, nomes sugeridos pela extensão, revisão e `.md` local. Repetir no WhatsApp com revisão manual. Critérios completos na [especificação, seção 16](docs/ESPECIFICACAO.md#16-critérios-de-aceite-do-piloto).

### Condições para iniciar

1. Q1 a Q4 decididas em 01/12/2026 com as recomendações. Ver [especificação, seção 18](docs/ESPECIFICACAO.md#18-perguntas-em-aberto).
2. Seu Apple ID no Xcode (Xcode › Settings › Accounts), para gerar a identidade Apple Development gratuita. Sem ela, o macOS pede as permissões de microfone e áudio a cada build.
3. Calls de teste: há calls todos os dias. Os cenários com roteiro pedem 15 minutos combinados, e os participantes precisam saber que a chamada será gravada.
4. Tickets 01, 02 e 03 podem começar juntos no Maestri. Os tickets estão em [docs/tickets](docs/tickets/).

### Versões para reproduzir os testes

macOS 27.2.1, Xcode 27.2, Swift 6.4.2, Firefox 161.0 e WhatsApp 26.46.74, num Apple M5 com 16 GB. Toda prova registra as versões usadas.

### Riscos sem confirmação

- **Isolamento por aba.** Pode não existir no Firefox. Nesse caso o piloto grava o Firefox inteiro, com aviso no seletor (D13).
- **Seletores do Meet.** O Google muda o DOM sem aviso. Mitigação: adaptador isolado, fixtures e revisão manual sempre disponível.
- **Qualidade em pt-BR.** Nenhum motor local foi medido em reuniões reais em português.
- **Diarização na faixa mista.** A separação de vozes de uma faixa já misturada pelo Meet pode errar em falas curtas e sobrepostas.
- **Permissões do macOS.** Sem assinatura estável, há pedidos repetidos. A permissão de áudio do sistema pode ganhar novas regras em versões futuras do macOS.
- **Repositório aninhado.** Esta pasta fica dentro do `Segundo-Cerebro`. Um `git add -A` naquele repositório adicionaria o Timbro como repositório embutido. Vale incluir `Timbro/` no `.gitignore` de lá.
