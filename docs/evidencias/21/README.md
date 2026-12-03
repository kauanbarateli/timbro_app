# Evidências do ticket 21 · Modo API

A prova daqui tem três camadas:

1. testes no `TimbroKit` com um servidor falso (`URLProtocol`): pedido, streaming, erros, novas tentativas, tempo esgotado, redirecionamento, a chave fora de erro, `Mirror` e log, o Keychain com um serviço só de teste, e a `Session` com a API no lugar do Claude Code;
2. o Timbro de verdade (build Debug, `--fake-session`) percorrendo o fluxo numa cópia isolada, com a API falsa e uma chave de teste inventada na hora;
3. capturas de Configurações › Arquivos e do painel, desenhadas pelo próprio app.

**Nenhuma chamada real foi feita**: não há chave de teste nesta máquina, e a chamada gasta dinheiro do Kauan. Nenhuma reunião real foi à API, ao git ou ao log.

## Como o app chama a API

`POST https://api.anthropic.com/v1/messages`, por `URLSession` (não há SDK oficial em Swift), seguindo a skill `claude-api`:

| Parte | Valor |
|---|---|
| Cabeçalhos | `x-api-key`, `anthropic-version: 2026-10-21`, `content-type: application/json` |
| Modelo | `claude-opus-5-5` (trocável em Configurações) |
| `max_tokens` | 64 000 (1 024 no **Testar conexão**) |
| `stream` | `true`, lido evento a evento |
| `system` | as instruções fixas do app, as mesmas do ticket 24 |
| `messages` | uma mensagem com a transcrição numerada; **só texto** |
| `output_config.effort` | `medium` (resumo e reunião curta) ou `low` (partes e teste); omitido no Haiku 4.5, que não o aceita |
| Reserva para recusa | em `api.anthropic.com`, com os modelos que aceitam: `anthropic-beta: server-side-fallback-2026-07-01` e `"fallbacks": "default"`. **A tentativa no modelo reserva é cobrada pelo preço dele.** |

- Sessão de rede efêmera: nada em cache no disco. Um redirecionamento não é seguido (levaria a chave e o texto a outro endereço).
- Tempo limite de 600 s por chamada, com as tentativas dentro (60 s no teste). Limite de pedidos (429), servidor ocupado (529) e erro do servidor (5xx) ganham mais duas tentativas, respeitando `retry-after` de até 60 s. Limite de gasto (`enforced_spend_limit_reached`) e os outros erros não são repetidos.
- A resposta só vale com `stop_reason` `end_turn` ou `stop_sequence`. `refusal` é recusa; `max_tokens` e `model_context_window_exceeded` são resposta cortada; stream que acaba sem `message_stop`, idem. A conferência das seções e das falas é a do ticket 24.

## Onde a chave fica

Só no Keychain de login: senha genérica, serviço `com.kauanbarateli.timbro.anthropic-api`, conta `api-key`, com o nome **Timbro: chave da API da Anthropic** no Acesso às Chaves. Fora dele, o app só a mantém em memória durante a chamada. Ela não vai para `UserDefaults`, arquivo, log, mensagem de erro nem `dump-state` (que diz só `hasKey`); o campo da janela se esvazia ao salvar, e um texto com cara de chave nos campos Modelo ou URL não é guardado. Com `--fake-session` ou `--preferences-suite`, o cofre é só em memória.

## O fluxo no app, com a API falsa

`docs/evidencias/21/verificar-fluxo.sh` monta uma cópia do Timbro com outro nome de executável, identificador e prefixo de depuração (os comandos não chegam ao Timbro de quem usa a máquina), com preferências, pasta de trabalho e socket próprios, sem som. A API é o `URLProtocol` do modo falso (`TIMBRO_FAKE_API`), e a chave de teste é gerada a cada execução. A saída está em [`fluxo-com-falsos/resultado.txt`](fluxo-com-falsos/resultado.txt), os estados em `fluxo-com-falsos/estados/`, e os `.md` em `fluxo-com-falsos/` (`B1-transcricao.md`, `B2-organizada.md` e `C1-revisada-e-organizada.md`).

A execução registrada aqui, no app com a `main` já integrada, passou nas **78 conferências** (macOS 27.2.1).

| Cenário | O que se viu |
|---|---|
| A · Configurações | a escolha começa no Claude Code; o botão da API troca e a aba diz o que sai; **Testar conexão** sem chave, com chave boa, recusada, no limite e sem rede; URL sem `https` recusada antes de a chave sair; URL própria sem o reserva; chave colada no campo Modelo não é guardada; nenhum controle sem nome para o VoiceOver |
| B · salva e organiza | enquanto a API não responde fica a transcrição; depois o mesmo arquivo vira a versão 2, com `organizado: true` |
| C · revisão | salvar a revisão organiza de novo, com o nome confirmado |
| D · falhas | chave recusada, limite de gasto, servidor ocupado (3 pedidos), tempo esgotado, sem rede, resposta cortada e sem chave (nenhum pedido); cada uma com o seu texto e **Tentar de novo**, que organiza depois que a chave é salva |
| E · painel fechado | o aviso **Reunião não organizada**; **Tentar de novo** organiza; **Entendi** deixa a transcrição, e nada mais sai |
| F · `kill -9` no meio | o `.md` fica inteiro, e a organização é refeita ao reabrir |
| G · desligado e volta | desligada, nada vai à API; de volta ao Claude Code, idem |
| H · desenho | o painel e Configurações em PNG |
| I · chave e texto | a chave de teste não aparece no log dos processos, nos estados, nas preferências, na pasta de trabalho nem na evidência; o log não leva fala, nome, resumo nem título ([`log-organizacao.txt`](fluxo-com-falsos/log-organizacao.txt)) |

## Telas

Desenhadas pelo próprio app, nos dois temas, em [`telas/`](telas/); a janela do roteiro, como estava em cada passo, em [`fluxo-com-falsos/janela/`](fluxo-com-falsos/janela/). Na execução do roteiro, o desenho fora da tela cortou a base do texto de exemplo do campo **Modelo** nas capturas claras; o corte não se repetiu em cinco desenhos seguintes do mesmo build (dois direto e três numa cópia isolada), e as capturas de `telas/claro` e `telas/escuro` vêm de um desses desenhos na cópia isolada.

| Captura | Tela |
|---|---|
| `02-arquivos` | Arquivos com o Claude Code do Mac |
| `02f-arquivos-api-sem-chave` | a API escolhida, sem chave |
| `02g-arquivos-api-testada` | com chave, **Testar conexão** funcionando |
| `02h-arquivos-api-falha-avancadas` | chave recusada, com a URL em **Opções avançadas** |
| `contraste/02f-arquivos-api-sem-chave` | a mesma, com **Aumentar Contraste** simulado: o campo da chave e os outros ganham o contorno |
| `fluxo-com-falsos/painel/23d-salvo-organizacao-api-falhou` | painel salvo com a falha da API e **Tentar de novo** |
| `fluxo-com-falsos/painel/24b-aviso-organizacao-api` | aviso do painel pronto |

## O caso real (do Kauan)

[`verificar-real.sh`](verificar-real.sh) usa só a reunião inventada do ticket 24:

```bash
docs/evidencias/21/verificar-real.sh --so-conferir
```

```bash
docs/evidencias/21/verificar-real.sh --gastar-a-api
```

Ele lê a chave de `ANTHROPIC_API_KEY` ou do item que o Timbro salva pela janela (o macOS pede permissão para o executável de teste: **Permitir**, não **Permitir Sempre**), nunca a imprime e diz o custo esperado: menos de US$ 0,05 (o teste de conexão abaixo de US$ 0,01 e a organização em torno de US$ 0,02 a 0,04, estimado com o consumo do ticket 24, cerca de 1,9 mil tokens de entrada e 750 de saída, pela tabela do Claude Opus 5.5). A saída vai para `docs/evidencias/21/real/`. O critério **Arquivo gerado num caso real com conteúdo de teste** fica para depois disso.

## Testes

`make test`, `make lint` e `make build`: [`make-test.txt`](make-test.txt), [`make-lint.txt`](make-lint.txt) e [`make-build.txt`](make-build.txt). Rodaram já com a `main` integrada (`d25256b`, as sobras do ticket 19): `make test` inteiro, em paralelo, com a máquina folgada, passou de primeira (888 testes do `TimbroKit` em 110 suítes, 310 da extensão e os dois roteiros de instalação); nenhuma suíte precisou rodar de novo em série. Os testes opcionais, que precisam de modelo baixado, gravação real ou dinheiro (Claude Code e API de verdade), foram pulados.

## O que não foi verificado

- Nenhuma chamada real à API: o formato do pedido segue a skill `claude-api` e é testado contra o servidor falso.
- O que o macOS pergunta ao ler a chave depois de uma atualização do app assinado ad hoc (o download público): pode pedir permissão de novo.
- O teclado na janela de Configurações (um agente não consegue torná-la a janela-chave); a árvore de acessibilidade e os botões acionados como o VoiceOver aciona foram conferidos.
- A aparência final das capturas ainda não passou pela aprovação do Kauan.
- A janela de verdade no tema claro: as capturas dela, em `fluxo-com-falsos/janela/`, saíram no tema escuro do Mac.

## Fica para outro ticket

- Configurações › Integrações mostrava o modo **API** como "Transcreve por um serviço externo, com a sua chave" e "Em breve". Corrigido na integração (02/12): a linha diz que a API organiza o texto com a chave, e aponta para **Em Arquivos**.
- `BridgeRelayTests` é instável com a máquina ocupada: em duas execuções completas anteriores falhou um teste diferente de cada vez ("o app manda um quadro acima de 64 KB: a ponte avisa frame_too_large" e "corpo que não é um objeto JSON: bad_frame", este com o roteiro da interface rodando junto) e nas execuções seguintes passou. A ponte não mudou nesta branch.
