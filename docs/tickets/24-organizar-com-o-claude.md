# 24 · Organizar com o Claude

**Status:** em andamento: falta o botão **Tentar de novo** no painel, que fica em `Controls` e espera o acabamento do ticket 19 entrar na `main`. Depois, a sua aprovação do formato. Evidência em [docs/evidencias/24/README.md](../evidencias/24/README.md).

Contexto: [especificação](../ESPECIFICACAO.md) (seção 11.1, D19, Q5) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**Por quê.** O Kauan quer que cada reunião, assim que transcrita, vá sozinha ao Claude para ser organizada. O conector MCP (ticket 22) não faz isso: nele, o Claude só lê quando alguém pede no app da IA. Aqui quem chama o Claude é o Timbro. Decisão do Kauan em 02/12: pelo Claude Code do Mac, logado na conta dele, sem chave de API; o `.md` organizado **substitui** o da transcrição.

**O que entrega.** Depois de salvar o `.md`, o app roda `claude -p` com o texto da reunião e troca o arquivo pela versão organizada: resumo, decisões, tarefas com responsável, tópicos e falas limpas. Um interruptor **Organizar com o Claude** em Configurações › Arquivos, ligado por padrão.

**Bloqueado por.** 18 (feito). **Trilha 2 · AFK + aprovação do formato · 2 dias.** **Toca:** Export (Markdown e `exportacoes.json`), o que roda depois de salvar (Session e exportação), um módulo novo de organização no `TimbroKit`, Configurações › Arquivos e o painel de arquivo salvo. Não toca Configurações › Integrações nem o conector MCP (ticket 22), nem as áreas do acabamento do ticket 19 (`Controls`, `Review`) enquanto ele não estiver na `main`.

- [x] Com o interruptor ligado, uma reunião salva vira sozinha o `.md` organizado (seção 11.1): resumo, decisões, tarefas com responsável e prazo, tópicos, e falas limpas com horário e quem falou. O front matter é do app e ganha `organizado: true`.
- [x] O Claude Code roda sem ferramentas, numa pasta vazia, com o texto pela entrada padrão e um tempo limite. As opções exatas vêm do `claude --help` desta máquina. O app acha o `claude` mesmo aberto pelo Finder, onde o PATH não é o do terminal, e Configurações diz se o achou. Conferir o login não gasta o plano.
- [x] Uma reunião sintética de 3h é organizada em partes, sem estourar o limite de resposta. A conferência recusa resposta vazia, cortada, sem as seções ou com falas faltando.
- [ ] Falha (sem Claude Code, sem login, limite do plano, tempo esgotado, resposta recusada) deixa o `.md` da transcrição, e o painel mostra **Tentar de novo**. Um `kill -9` no meio da organização não perde nada, e ela pode ser refeita ao reabrir. *(Tudo feito menos o botão: o painel salvo diz o motivo, o painel pronto avisa com **Entendi**, e `Session.retryOrganization()` está testado.)*
- [x] Salvar a revisão de falantes organiza de novo com os nomes novos. Um arquivo editado por fora não é sobrescrito (regras de nova versão, seção 11).
- [x] Nem o texto enviado nem a resposta aparecem no log fora dos dados privados do `os.Logger`.
- [x] Testes com um `claude` falso (um script) para sucesso, partes, falha, tempo esgotado e resposta ruim, e um gancho no modo falso (`--fake-session`) para percorrer o fluxo sem o Claude de verdade. No máximo três chamadas reais, com reunião sintética curta, para conferir o formato, com o consumo de tokens anotado na evidência.

**Evidência.** Em `docs/evidencias/24/`: o antes e o depois de uma reunião sintética, o fluxo falso de ponta a ponta e as chamadas reais com o consumo. O Kauan aprova o formato do `.md` organizado.
