# Timbro · Backlog e cronograma

**Versão 0.2 · 01/12/2026.** Tickets em fatias verticais: cada um entrega algo demonstrável de ponta a ponta e cabe numa sessão de agente. Cada ticket tem um arquivo em [tickets/](tickets/) para os agentes do Maestri pegarem. Base: [especificação](ESPECIFICACAO.md) e [provas](PROVAS.md).

## Como ler

- **Tipo.** **AFK**: o agente faz e verifica sozinho. **HITL**: precisa de você para uma call, uma permissão, uma chave ou uma aprovação visual.
- **Trilha.** Quem pega o ticket no Maestri. Trilhas 1 e 2 são agentes Swift. A trilha 3 cuida da extensão, da ponte do lado do navegador e das configurações.
- **Estimativa.** Dias úteis de agente, incluindo testes. O plano original estimava o piloto em 16 a 23 dias de uma pessoa. O recorte pessoal e as três trilhas em paralelo derrubam o calendário. Como há calls todos os dias, o ritmo depende mais do resultado das provas que da agenda.
- **Status.** Cada arquivo de ticket começa em **a fazer**. O agente muda para **em andamento** ao pegar e para **feito** ao entregar a evidência. Um ticket só começa quando todos os bloqueios estão **feitos**.
- **Toca.** Áreas que o ticket altera. Dois tickets que tocam a mesma área não rodam ao mesmo tempo.
- **Bloqueado por.** Só o que realmente impede o início.

## Mapa

| # | Ticket | Bloqueado por | Trilha | Tipo | Estimativa | Demonstra |
|---|---|---|---|---|---:|---|
| [01](tickets/01-esqueleto-do-app-e-do-repositorio.md) | Esqueleto do app e do repositório | — | 1 | AFK | 1 | Ícone flutuante sobre o Meet em tela cheia. `make test` verde. |
| [02](tickets/02-prova-a-captura-em-duas-faixas.md) | Prova A · captura em duas faixas | — | 2 | HITL | 1,5 | Relatório de escopo de captura e método escolhido. |
| [03](tickets/03-prova-b-sinais-do-meet-e-contrato-da-ponte.md) | Prova B · sinais do Meet e contrato da ponte | — | 3 | HITL | 1,5 | Relatório de sinais, contrato v1 e fixtures de DOM. |
| [04](tickets/04-prova-a2-motor-local.md) | Prova A2 · motor local | 02 | 2 | AFK + aprovação | 1 | Motor de transcrição e diarização escolhidos. |
| [05](tickets/05-gravar-o-microfone-e-salvar-um-markdown.md) | Gravar o microfone e salvar um Markdown | 01 | 1 | AFK | 1,5 | `.md` com as suas falas na pasta Reuniões. |
| [06](tickets/06-audio-da-reuniao-em-faixa-separada.md) | Áudio da reunião em faixa separada | 02, 05 | 1 | AFK + call curta | 1 | Chamada de WhatsApp vira `.md` com as duas pessoas. |
| [07](tickets/07-pausa-quedas-de-fonte-e-troca-de-dispositivo.md) | Pausa, quedas de fonte e troca de dispositivo | 06 | 1 | AFK | 1 | Pausas descontadas e lacuna anotada no arquivo. |
| [08](tickets/08-recuperacao-pasta-indisponivel-e-versoes.md) | Recuperação, pasta indisponível e versões | 07 | 2 | AFK | 1 | Processo encerrado à força e sessão recuperada. |
| [09](tickets/09-separar-participantes.md) | Separar participantes | 04, 06 | 1 | AFK + call | 1,5 | Três vozes viram Participante 1, 2 e 3. |
| [10](tickets/10-revisao-de-falantes.md) | Revisão de falantes | 09 | 1 | AFK + aprovação | 1,5 | Renomear um grupo gera nova versão do arquivo. |
| [11](tickets/11-ponte-nativa-e-vinculo-no-app.md) | Ponte nativa e vínculo no app | 03, 05 | 2 | AFK | 1,5 | Cliente de teste vincula e o painel mostra "Meet vinculado". |
| [12](tickets/12-extensao-firefox-vincular-esta-aba.md) | Extensão Firefox: vincular esta aba | 03 | 3 | AFK + aprovação | 1,5 | Popup com todos os estados e vínculo que sobrevive à recarga. |
| [13](tickets/13-sinais-de-nome-na-sessao.md) | Sinais de nome na sessão | 11, 12 | 3 | AFK | 1 | Sinais do Meet gravados na sessão, sem os de pausa. |
| [14](tickets/14-sugestao-de-nomes.md) | Sugestão de nomes | 10, 13 | 1 | AFK | 1,5 | Nomes do Meet sugeridos no arquivo e na revisão. |
| [15](tickets/15-instalacao-persistente.md) | Instalação persistente | 11, 12 | 3 | HITL | 0,5 | App e extensão funcionando depois de reiniciar o Mac. |
| [16](tickets/16-piloto-real.md) | Piloto real | 08, 14, 15 | 1 | HITL | 1 | **Piloto Firefox.** Meet de 3 pessoas e WhatsApp. |
| [17](tickets/17-icones-flutuantes-e-aparencia.md) | Ícones flutuantes e Aparência | 07 | 2 | AFK + aprovação | 2 | Cinco estilos com amplitude real e Reduzir Movimento. |
| [18](tickets/18-configuracoes-arquivos-instrucoes-e-integracoes.md) | Configurações: Arquivos, Instruções e Integrações | 05, 11 | 3 | AFK + aprovação | 1,5 | Quatro abas persistentes e bloco da extensão. |
| [19](tickets/19-acessibilidade-e-acabamento.md) | Acessibilidade e acabamento | 17, 18 | 2 | HITL | 1 | Teclado, VoiceOver, monitores e comparação com os quadros. |
| [20](tickets/20-chrome-e-chromium.md) | Chrome e Chromium | 16 | 3 | HITL | 1 | Mesmo roteiro do Firefox nos dois navegadores. |
| [21](tickets/21-modo-api.md) | Modo API | 18, Q5 | 3 | AFK + chave de teste | 1,5 | A reunião salva é organizada pela Messages API, com a chave no Keychain. |
| [22](tickets/22-modo-harness.md) | Modo Harness | 18, Q6 | 3 | AFK | 1,5 | O Claude Desktop e o Claude Code listam, leem e buscam as reuniões salvas por um conector MCP local, só de leitura. |
| [23](tickets/23-motor-parakeet.md) | Motor Parakeet selecionável | 04, 09, 18 | 2 | AFK | 1 | A mesma gravação transcrita pelo Parakeet, escolhido em Configurações. |
| [24](tickets/24-organizar-com-o-claude.md) | Organizar com o Claude | 18 | 2 | AFK + aprovação | 2 | Reunião salva vira, sozinha, o `.md` organizado pelo Claude Code logado. |
| [25](tickets/25-distribuicao-para-outras-pessoas.md) | Distribuição para outras pessoas | 15, 22, 24 | 2 | AFK | 1 | `make release` gera o app e a extensão para a página, e o Timbro funciona do zero noutro Mac. |
| [26](tickets/26-organizacao-de-reunioes-longas.md) | Organização de reuniões longas | 21, 24 | 2 | AFK | 1 | A reunião sai organizada em qualquer tamanho (repete, divide, continua de onde parou), e dá para gravar outra enquanto isso. |
| [27](tickets/27-icone-que-nao-parece-gravando.md) | Ícone que não parece gravando | 17 | 2 | AFK + aprovação | 0,5 | Num ambiente barulhento, as barras do ícone continuam se mexendo com a fala, e a gravação fica igual. |
| [28](tickets/28-transcricao-durante-a-gravacao.md) | Transcrição durante a gravação | 07, 08, 23 | 1 | AFK + reunião real | 2 | Ao parar uma reunião longa, a transcrição já está pronta em segundos, com a mesma qualidade. |
| [29](tickets/29-orientacoes-para-o-claude.md) | Orientações para o Claude | 18, 24, 26, 30 | 3 | AFK + aprovação | 1,5 | Em Instruções, a pessoa orienta o Claude e pede seções extras, que saem no `.md` organizado. |
| [30](tickets/30-organizacao-mais-rapida.md) | Organização mais rápida | 26 | 2 | AFK | 1 | As chamadas ao Claude de uma reunião rodam em paralelo: 1 h 30 min organizada em cerca de 1,5 min. |
| [31](tickets/31-parakeet-ultra-com-termos-preferidos.md) | Parakeet Ultra com termos preferidos | 23, 28 | 2 | AFK | 1,5 | O Parakeet vira o Ultra (menos erros, mesma velocidade), sem deixar sem motor quem tem o v3, e usa os termos preferidos se a prova em pt-BR mostrar ganho. |
| [32](tickets/32-build-release-no-uso-diario.md) | Build Release no uso diário | 25 | 1 | AFK | 1 | A medida Debug contra Release por etapa e uma atualização segura do Timbro Release em Aplicativos, com Abrir ao iniciar sessão funcionando. |
| [33](tickets/33-separacao-de-vozes-durante-a-gravacao.md) | Separação de vozes durante a gravação | 09, 28 | 1 | AFK + reunião real | 2 | A separação de vozes anda durante a gravação: ao parar uma reunião de 30 min, a espera cai para poucos segundos, com a mesma qualidade. |
| [34](tickets/34-motor-na-nuvem-opcional.md) | Motor na nuvem, opcional | 31, 33, 35 | 1 | AFK | 2 | Transcrever na nuvem (AssemblyAI), desligado por padrão, com o motor local de reserva e a chave no Keychain. |
| [35](tickets/35-configuracoes-com-barra-lateral.md) | Configurações com barra lateral | 18, 19, 29 | 3 | AFK + aprovação | 2 | Configurações no padrão dos Ajustes do Sistema, com barra lateral, seções que agrupam o que se configura junto e textos revistos. |
| [36](tickets/36-avaliacao-de-transcricao.md) | Avaliação de transcrição versionada | 31, 33 | 2 | AFK | 1,5 | `make eval` mede cada motor num conjunto fixo de reuniões sintéticas em pt-BR (erro, termos, tempo) e guarda a tabela; `make eval-rapido` confere pisos. |
| [37](tickets/37-ouvido-como.md) | "Ouvido como" nos termos preferidos | 36 | 2 | AFK | 1 | Cada termo preferido aceita apelidos, trocados depois de qualquer motor, com a troca à vista na revisão. |
| [38](tickets/38-termos-no-motor-da-apple.md) | Termos preferidos no motor da Apple | 36 | 2 | AFK | 0,5 | O motor da Apple, ao vivo e por arquivo, recebe os termos preferidos, se a medição mostrar ganho. |
| [39](tickets/39-corte-de-silencio.md) | Corte de silêncio antes do motor | 36, 40 | 1 | AFK | 1,5 | As pausas longas saem da cópia que vai ao Parakeet e à nuvem, com um mapa de tempo que devolve cada fala ao instante certo. |
| [40](tickets/40-filtro-e-nivelamento.md) | Filtro e nivelamento | 36 | 1 | AFK | 1 | Passa-altas, nivelamento da fala e limitador na cópia que vai ao motor, ligados por padrão só se a medição mostrar ganho. |
| [41](tickets/41-cancelamento-de-eco.md) | Cancelamento de eco | 36, 40 | 1 | AFK | 1,5 | Sem fones, a voz remota que vaza no microfone sai do sinal (LocalVQE, com a faixa da reunião de referência) antes do motor. |
| [42](tickets/42-limpeza-local.md) | Limpeza local sem o Claude | 36 | 3 | AFK | 1,5 | Sem o Claude, o modelo da Apple no Mac tira "hum" e "né" e pontua, trecho a trecho, com guarda contra texto inventado. |
| [43](tickets/43-transcrever-de-novo.md) | Transcrever de novo com outro motor | 36 | 3 | AFK | 1 | Enquanto o áudio existe, a reunião pode ser transcrita de novo com outro motor. |

## Dependências e caminho crítico

```mermaid
graph LR
  T01[01 Esqueleto] --> T05[05 Microfone para Markdown]
  T02[02 Prova A] --> T04[04 Motor local]
  T02 --> T06
  T05 --> T06[06 Áudio da reunião]
  T06 --> T07[07 Pausa e quedas]
  T07 --> T08[08 Recuperação]
  T04 --> T09
  T06 --> T09[09 Participantes]
  T09 --> T10[10 Revisão]
  T03[03 Prova B] --> T11[11 Ponte no app]
  T05 --> T11
  T03 --> T12[12 Extensão: vincular]
  T11 --> T13[13 Sinais de nome]
  T12 --> T13
  T10 --> T14[14 Sugestão de nomes]
  T13 --> T14
  T11 --> T15[15 Instalação]
  T12 --> T15
  T08 --> T16[16 Piloto real]
  T14 --> T16
  T15 --> T16
  T07 --> T17[17 Ícones]
  T05 --> T18[18 Configurações]
  T11 --> T18
  T17 --> T19[19 Acabamento]
  T18 --> T19
  T16 --> T20[20 Chrome e Chromium]
  T18 --> T21[21 API]
  T18 --> T22[22 Harness]
  T18 --> T24[24 Organizar com o Claude]
  T24 --> T25[25 Distribuição]
  T22 --> T25
  T15 --> T25
  T21 --> T26[26 Reuniões longas]
  T24 --> T26
  T17 --> T27[27 Ícone gravando]
  T23 --> T28[28 Transcrição ao vivo]
  T08 --> T28
  T26 --> T30[30 Organização rápida]
  T30 --> T29[29 Orientações]
  T18 --> T29
  T23 --> T31[31 Parakeet Ultra]
  T28 --> T31
  T25 --> T32[32 Build Release]
  T09 --> T33[33 Vozes ao vivo]
  T28 --> T33
  T29 --> T35[35 Barra lateral]
  T19 --> T35
  T31 --> T34[34 Motor na nuvem]
  T33 --> T34
  T35 --> T34
```

**Caminho crítico do piloto:** 01 → 05 → 06 → 09 → 10 → 14 → 16, cerca de 9 dias úteis. As provas 02 e 04 precisam terminar antes do 06 e do 09. A cadeia da extensão (03 → 11 e 12 → 13) corre em paralelo e precisa terminar antes do 14.

**Em paralelo desde o primeiro dia:** 01, 02 e 03. Depois: 11 e 12 enquanto a trilha 1 faz 05 a 07, e 08, 17 e 18 enquanto a trilha 1 faz 09 e 10.

## Cronograma

| Dia útil | Trilha 1 (Swift) | Trilha 2 (Swift) | Trilha 3 (extensão) | Você |
|---|---|---|---|---|
| 1 | 01 Esqueleto | 02 Prova A: executável | 03 Prova B: extensão e host | Entrar com o Apple ID no Xcode. Combinar 15 min de roteiro numa call do dia seguinte. |
| 2 | 05 Microfone para Markdown | 02 Rodar cenários, depois 04 | 03 Call de 3 pessoas, contrato v1 | Provas A e B nas calls do dia, cerca de 2 h. |
| 3 | 05, depois 06 | 04, depois 11 | 12 Extensão | Conferir a amostra de transcrição. |
| 4 | 06, depois 07 | 11 | 12, depois 13 | Call curta de WhatsApp para o 06. |
| 5 | 09 Participantes | 08 Recuperação | 13, depois 15 | Chaves AMO para o 15. |
| 6 | 09, depois 10 | 17 Ícones | 18 Configurações | Aprovar capturas de tela. |
| 7 | 10, depois 14 | 17 | 18 | — |
| 8 | 14 | 19 Acabamento | Correções | Aprovar o acabamento. |
| 9 | 16 Piloto | Correções | Correções | Piloto: Meet de 3 pessoas e WhatsApp. |
| 10 a 12 | Margem para correções do piloto | — | 20 Chrome e Chromium | Instalar Chrome e Chromium. |
| Depois | — | — | 21 API e 22 Harness saíram em 02/12. Falta o caso real do 21, com a sua chave. | Instalar o conector e pedir um resumo (22). Salvar a chave e rodar `verificar-real.sh` (21). |

**Piloto Firefox:** dia 9 no melhor caso, de 9 a 12 dias úteis com margem. **Escopo completo sem API e Harness:** cerca de 12 dias úteis. **Com API e Harness:** de 14 a 16 dias úteis; o Harness e a API já estão feitos, a API sem o caso real com a chave.

### O que pode mudar as estimativas

| Fator | Efeito |
|---|---|
| Tap sem captura do Firefox e ScreenCaptureKit misturando abas | Mais 1 a 2 dias para captura do sistema com seleção explícita. |
| Nenhum motor local com WER de até 15% em pt-BR | Mais 1 a 2 dias para modelo maior e vocabulário, ou aceitar a perda. |
| Diarização fraca na faixa mista do Meet | O 09 cresce, ou o piloto sai com revisão por fala. |
| Meet sem sinais confiáveis | O 13 e o 14 encolhem cerca de 1 dia, e as sugestões ficam desligadas. |
| Sem assinatura estável | Permissões pedidas a cada build, com perda de meio a 1 dia ao longo do projeto. |
| Calls de teste | Risco baixo: há calls todos os dias. Os cenários com roteiro pedem 15 min combinados. |
| Agentes editando a Sessão ao mesmo tempo | Conflitos de merge. As trilhas acima evitam isso. |

## Tickets

Cada ticket tem o que entrega, bloqueios, trilha, áreas que toca, critérios de aceite e evidência.

- [01 · Esqueleto do app e do repositório](tickets/01-esqueleto-do-app-e-do-repositorio.md)
- [02 · Prova A · captura em duas faixas](tickets/02-prova-a-captura-em-duas-faixas.md)
- [03 · Prova B · sinais do Meet e contrato da ponte](tickets/03-prova-b-sinais-do-meet-e-contrato-da-ponte.md)
- [04 · Prova A2 · motor local](tickets/04-prova-a2-motor-local.md)
- [05 · Gravar o microfone e salvar um Markdown](tickets/05-gravar-o-microfone-e-salvar-um-markdown.md)
- [06 · Áudio da reunião em faixa separada](tickets/06-audio-da-reuniao-em-faixa-separada.md)
- [07 · Pausa, quedas de fonte e troca de dispositivo](tickets/07-pausa-quedas-de-fonte-e-troca-de-dispositivo.md)
- [08 · Recuperação, pasta indisponível e versões](tickets/08-recuperacao-pasta-indisponivel-e-versoes.md)
- [09 · Separar participantes](tickets/09-separar-participantes.md)
- [10 · Revisão de falantes](tickets/10-revisao-de-falantes.md)
- [11 · Ponte nativa e vínculo no app](tickets/11-ponte-nativa-e-vinculo-no-app.md)
- [12 · Extensão Firefox: vincular esta aba](tickets/12-extensao-firefox-vincular-esta-aba.md)
- [13 · Sinais de nome na sessão](tickets/13-sinais-de-nome-na-sessao.md)
- [14 · Sugestão de nomes](tickets/14-sugestao-de-nomes.md)
- [15 · Instalação persistente](tickets/15-instalacao-persistente.md)
- [16 · Piloto real](tickets/16-piloto-real.md)
- [17 · Ícones flutuantes e Aparência](tickets/17-icones-flutuantes-e-aparencia.md)
- [18 · Configurações: Arquivos, Instruções e Integrações](tickets/18-configuracoes-arquivos-instrucoes-e-integracoes.md)
- [19 · Acessibilidade e acabamento](tickets/19-acessibilidade-e-acabamento.md)
- [20 · Chrome e Chromium](tickets/20-chrome-e-chromium.md)
- [21 · Modo API](tickets/21-modo-api.md)
- [22 · Modo Harness](tickets/22-modo-harness.md)
- [23 · Motor Parakeet selecionável](tickets/23-motor-parakeet.md)
- [24 · Organizar com o Claude](tickets/24-organizar-com-o-claude.md)
- [25 · Distribuição para outras pessoas](tickets/25-distribuicao-para-outras-pessoas.md)
- [26 · Organização de reuniões longas](tickets/26-organizacao-de-reunioes-longas.md)
- [27 · Ícone que não parece gravando](tickets/27-icone-que-nao-parece-gravando.md)
- [28 · Transcrição durante a gravação](tickets/28-transcricao-durante-a-gravacao.md)
- [29 · Orientações para o Claude](tickets/29-orientacoes-para-o-claude.md)
- [30 · Organização mais rápida](tickets/30-organizacao-mais-rapida.md)
- [31 · Parakeet Ultra com termos preferidos](tickets/31-parakeet-ultra-com-termos-preferidos.md)
- [32 · Build Release no uso diário](tickets/32-build-release-no-uso-diario.md)
- [33 · Separação de vozes durante a gravação](tickets/33-separacao-de-vozes-durante-a-gravacao.md)
- [34 · Motor na nuvem, opcional](tickets/34-motor-na-nuvem-opcional.md)
- [35 · Configurações com barra lateral](tickets/35-configuracoes-com-barra-lateral.md)
- [36 · Avaliação de transcrição versionada](tickets/36-avaliacao-de-transcricao.md)
- [37 · "Ouvido como" nos termos preferidos](tickets/37-ouvido-como.md)
- [38 · Termos preferidos no motor da Apple](tickets/38-termos-no-motor-da-apple.md)
- [39 · Corte de silêncio antes do motor](tickets/39-corte-de-silencio.md)
- [40 · Filtro e nivelamento](tickets/40-filtro-e-nivelamento.md)
- [41 · Cancelamento de eco](tickets/41-cancelamento-de-eco.md)
- [42 · Limpeza local sem o Claude](tickets/42-limpeza-local.md)
- [43 · Transcrever de novo com outro motor](tickets/43-transcrever-de-novo.md)
