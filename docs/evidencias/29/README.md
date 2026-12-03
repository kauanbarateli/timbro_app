# Evidências do ticket 29 · Orientações para o Claude

Nenhuma chamada ao Claude de verdade nem à API, nenhuma reunião real e nenhum som. As reuniões são as inventadas do modo falso (`DebugMeetScript`) e dos testes.

## O que prova o quê

| Critério | Onde |
|---|---|
| Pedido, conferência, Markdown, compatibilidade, validação e retomada | testes do `TimbroKit`: `OrganizationGuidanceTests` ([testes.txt](testes.txt)) |
| Congelamento | `SessionGuidanceTests` e os cenários A, C e D do roteiro |
| Configurações (campos, avisos, prévia) | `SettingsGuidanceTests`, `LocalInstructionsTests`, as capturas e o cenário F |
| Modo falso: uma reunião organizada com duas seções extras | cenário A, com o `.md` em [fluxo-com-falsos/A-organizada.md](fluxo-com-falsos/A-organizada.md) |
| `make test` e `make lint` | [make-test.txt](make-test.txt) (1018 testes Swift em 122 conjuntos; 392 do vitest, 2 pulados) e [make-lint.txt](make-lint.txt) |

A primeira execução do `make test` falhou em um teste da ponte (`BridgeRelayTests`, "o navegador fecha a entrada": o quadro não chegou em 3 s). A ponte não muda nesta branch, o [ticket 21](../21/README.md) já anotou a instabilidade desses testes com a máquina ocupada, e a execução seguinte, a guardada aqui, passou inteira.

## O fluxo no app, com o Claude falso

[`verificar-fluxo.sh`](verificar-fluxo.sh) monta uma cópia isolada do Timbro (`docs/evidencias/19/isolar.sh`, com um prefixo de depuração só dele, preferências, pasta de trabalho e socket próprios), com `--fake-session` e `TIMBRO_FAKE_CLAUDE=ok`, e grava `files.organizeWithClaude` no conjunto de teste antes de abrir. A janela de Configurações é desenhada sem aparecer. As 26 verificações passaram; a saída está em [fluxo-com-falsos/resultado.txt](fluxo-com-falsos/resultado.txt).

| Cenário | O que se viu |
|---|---|
| A · mudadas durante a gravação | com **Riscos** e **Perguntas em aberto** no começo e **Custos** posta no meio, o `.md` organizado sai com as duas primeiras entre **Tarefas** e **Transcrição**, e o `manifesto.json` guarda as de quando começou |
| B · a reunião seguinte | sai com **Custos** |
| C · **Tentar de novo** | depois de uma falha, e de mudar os campos, a repetição usa as da gravação |
| D · `kill -9` na organização | ao reabrir, ela é refeita com as da gravação |
| E · reabrir | os campos voltam como ficaram; sem orientações nem seções, o `.md` tem só os quatro títulos |
| F · limites | a sexta seção e "resumo:" são recusadas, com o motivo na janela; uma chave colada nas orientações não é guardada, nem nas preferências |
| G · a aba na cópia | desenhada em [fluxo-com-falsos/instrucoes-na-copia.png](fluxo-com-falsos/instrucoes-na-copia.png); os controles como o VoiceOver os lê em [fluxo-com-falsos/acessibilidade-instrucoes.txt](fluxo-com-falsos/acessibilidade-instrucoes.txt), nenhum sem nome. As duas áreas de texto aparecem como `desligado` no despejo, como a de **Nomes e termos preferidos** já aparecia no ticket 19 |
| H · log | as linhas da organização em [fluxo-com-falsos/log-organizacao.txt](fluxo-com-falsos/log-organizacao.txt); nenhuma leva orientação, nome de seção nem texto da reunião |

## Capturas, para a aprovação visual

`Timbro --render-settings <pasta> 1.5 --fake-session`, nos dois temas. É a aba **Instruções** inteira.

| Estado | Claro | Escuro |
|---|---|---|
| vazia, organização desligada | [06](telas/claro/06-organizacao-vazia.png) | [06](telas/escuro/06-organizacao-vazia.png) |
| com orientações, duas seções, sugestões e prévia | [06b](telas/claro/06b-organizacao-com-orientacoes.png) | [06b](telas/escuro/06b-organizacao-com-orientacoes.png) |
| cinco seções (lista cheia) | [06c](telas/claro/06c-organizacao-lista-cheia.png) | [06c](telas/escuro/06c-organizacao-lista-cheia.png) |
| avisos: texto acima do limite e nome recusado | [06d](telas/claro/06d-organizacao-avisos.png) | [06d](telas/escuro/06d-organizacao-avisos.png) |

Com `TIMBRO_INCREASE_CONTRAST=1` (**Aumentar Contraste**): [claro](telas/aumentar-contraste/06b-claro.png) e [escuro](telas/aumentar-contraste/06c-escuro.png). Os cartões, os campos e a prévia ganham contorno.

O que olhar:

- a seção fica entre **Formato** e **Licenças**, separada por uma linha de cada lado: acima é a transcrição neste Mac, e dali em diante o texto que vai ao Claude;
- com a organização desligada, um aviso manda ligar em **Arquivos**;
- a prévia é o `.md` organizado de uma reunião inventada, feito pelo mesmo código que escreve o arquivo, sem o front matter e com uma fala só;
- as sugestões somem quando entram; com cinco seções, o campo e **Adicionar** desligam.

## Escolhas feitas aqui

- **Formato fechado.** Quando há orientações ou seções extras, o pedido repete depois delas quais títulos `##` valem, e as partes da transcrição seguem as regras dela.
- **Texto que parece chave.** Um texto com `sk-ant-` não é guardado nas preferências nem vai ao Claude; a janela avisa e mantém o que a pessoa digitou até ela apagar.
- **Texto acima de 1 500.** O campo aceita, avisa, e só os primeiros 1 500 caracteres vão ao Claude.
- **Linha `##` nas orientações.** Perde os `#` e vira texto comum.
- **Prancha 06.** A prancha previa um bloco de instruções editável e um exemplo escuro. Aqui o texto é um campo do estilo das outras abas, e o exemplo escuro é a prévia do `.md`.

## O que não foi verificado

- **Com o Claude de verdade.** Que ele siga as orientações e devolva as seções pedidas, só uma chamada real mostra; o que o app faz se ele não seguir (seção que falta, `##` inventado, transcrição pedindo seções) está nos testes. Uma chamada real é do Kauan.
- **VoiceOver e Tab de verdade.** A árvore de acessibilidade foi lida de dentro do app. O Tab entre os controles de uma janela comum só se vê com o app ativo (ticket 19).
- **Aprovação visual**, que é do Kauan.
