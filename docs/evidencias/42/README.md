# Evidências do ticket 42 · Limpeza local sem o Claude

Só material sintético: o conjunto [conjunto.json](conjunto.json), a reunião longa inventada e as falas do modo falso. Nenhuma reunião real, nenhuma chamada ao Claude, à API ou à nuvem. O modelo medido é o do Apple Intelligence, no próprio Mac.

## O que prova o quê

| Critério | Onde |
|---|---|
| Disponibilidade, variantes de pedido, taxa de falha, vazão, janela de contexto e a decisão do padrão (desligada) | [medicoes.md](medicoes.md), com as saídas caso a caso em [saidas-variantes.tsv](saidas-variantes.tsv); o teste que mede é o `RealLocalCleanupTests` |
| A conferência de cada trecho | testes `CleanupGuardTests` |
| Salvar, limpar, recusar, falhar, indisponível, revisão, transcrever de novo, gravar outra reunião e retomada | testes `SessionCleanupTests` e o roteiro abaixo |
| Configurações | testes `CleanupSettingsTests`, as capturas e o cenário E |
| Rótulos para o VoiceOver (o interruptor com nome, estado e explicação; o andamento no painel) | a árvore de acessibilidade, nos cenários de abertura, A e E do roteiro |
| `.md` e `documento.json` com o original e o limpo | `MarkdownRendererTests`, `SessionCleanupTests`, cenário A ([antes](fluxo-com-falsos/A1-transcricao.md), [depois](fluxo-com-falsos/A2-limpa.md)) |
| `make test` e `make lint` (1.248 testes Swift, 392 da extensão) | [make-test.txt](make-test.txt) e [make-lint.txt](make-lint.txt) |

## O fluxo no app, com o modelo falso

[`verificar-fluxo.sh`](verificar-fluxo.sh) monta uma cópia isolada do Timbro (outro executável, identificador e prefixo de depuração, com preferências, pasta de trabalho e socket próprios), com `--fake-session` e `TIMBRO_FAKE_LOCAL_CLEANUP`, sem tomar o teclado. A saída está em [fluxo-com-falsos/resultado.txt](fluxo-com-falsos/resultado.txt), e os estados usados, em `fluxo-com-falsos/estados/`.

| Cenário | O que se vê |
|---|---|
| A · salva e limpa | o `.md` da transcrição sai primeiro; o painel diz **Limpando no Mac…**; depois o mesmo arquivo ganha a versão 2, com `limpo: true`, e o `documento.json` guarda os dois textos |
| B · revisão | o arquivo revisado segue limpo, sem chamar o modelo de novo |
| L · transcrever de novo | o texto novo (ticket 43) passa pela limpeza no lugar do anterior, na versão 4 do mesmo arquivo ([arquivo](fluxo-com-falsos/L1-retranscrita.md)) |
| C · invenção | a conferência recusa, e a fala fica como foi reconhecida |
| D · modelo falhando | a transcrição fica, e o painel diz o motivo |
| E · sem o Apple Intelligence | o interruptor desligado e explicado; uma limpeza pedida diz o motivo |
| F · desligada e Claude | nada é limpo; com o Claude organizando, a limpeza não roda |
| G · congelamento | vale o que estava ligado ao começar a gravar |
| H · outra gravação | a limpeza da anterior espera e termina depois, e o painel conta |
| I · `kill -9` | o `.md` fica inteiro; ao reabrir, só as falas que faltavam vão ao modelo |
| J · log | as linhas em [fluxo-com-falsos/log-limpeza.txt](fluxo-com-falsos/log-limpeza.txt), sem texto |
| K · capturas | abaixo |

## Capturas

`Timbro --render-settings` e `--render-states`, desenhadas pelo próprio app.

| Estado | Claro | Escuro |
|---|---|---|
| Organização, opção desligada | [04](fluxo-com-falsos/telas/claro/) | [04](fluxo-com-falsos/telas/escuro/) |
| ligada | [04j](fluxo-com-falsos/telas/claro/04j-organizacao-limpeza-ligada.png) | [04j](fluxo-com-falsos/telas/escuro/04j-organizacao-limpeza-ligada.png) |
| indisponível | [04k](fluxo-com-falsos/telas/claro/04k-organizacao-limpeza-indisponivel.png) | [04k](fluxo-com-falsos/telas/escuro/04k-organizacao-limpeza-indisponivel.png) |

O painel de arquivo salvo, nos quatro estados: `fluxo-com-falsos/telas/26*.png`.

## Escolhas feitas aqui

- **Fala por fala, com conferência.** Um modelo pequeno inventa e perde autocorreções; nada do que ele devolve entra sem passar pela comparação com o original.
- **O `.md` sai primeiro.** A limpeza é um segundo passo, como a organização: uma falha nunca atrasa nem perde a transcrição.
- **Espera enquanto grava.** O motor neural é um só; a limpeza da anterior não disputa com a transcrição da nova.
- **Sem botão de tentar de novo** e sem painel que se abre por falha: a limpeza é um acabamento.
- **O `make update` não recusa** com a limpeza em andamento: o que já saiu está em `limpeza.json`, e o app reaberto continua.
- **Revisão** mostra o texto reconhecido: a janela é do ticket 43.

## O que não foi verificado

- Uma reunião real com a limpeza ligada: é do Kauan.
- Um Mac sem o Apple Intelligence de verdade: o motivo indisponível é o do modelo falso e dos testes.
- Não houve conferência com o VoiceOver de verdade; os anúncios são os do código e do despejo.
