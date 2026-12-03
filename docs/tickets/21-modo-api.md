# 21 · Modo API

**Status:** feito, menos o caso real com a chave. Evidência em [docs/evidencias/21/README.md](../evidencias/21/README.md).

Contexto: [especificação](../ESPECIFICACAO.md) (seção 11.1, seção 12, D19, Q5) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** Outro jeito de organizar a reunião: pela Messages API da Anthropic, com uma chave, em vez do Claude Code do Mac. É o caminho de quem instala pela página, porque um produto distribuído não pode oferecer o login do claude.ai. Sai só o texto da reunião; o áudio nunca sai. **Transcrever por API, mandando áudio, fica fora**: a transcrição continua local.

Em **Configurações › Arquivos › Organizar com o Claude**, a escolha entre **Claude Code do Mac** e **Chave da API da Anthropic**. A organização continua desligada por padrão (D20). Com a API: a chave, guardada só no Keychain; o modelo (padrão `claude-opus-5-5`); a URL nas opções avançadas (padrão `https://api.anthropic.com`); e **Testar conexão**, com um texto inventado. Em falha, fica o `.md` da transcrição, e o painel diz o motivo com **Tentar de novo** ou **Entendi**, que fica com o Local por escolha explícita.

**Bloqueado por.** 18 e a resposta da Q5 (feitos). **Trilha 3 · AFK + chave de teste · 1,5 dia.** **Toca:** o módulo de organização do `TimbroKit` (e um invólucro do Keychain), as preferências da organização, Configurações › Arquivos, os falsos do modo de teste e as docs. Não toca Configurações › Integrações, a extensão, a ponte, a revisão nem a página.

- [x] Configurações › Arquivos escolhe quem organiza e, com a API, pede chave, modelo e URL, e diz que sai só o texto, que o áudio fica no Mac e que o uso é cobrado na conta da API.
- [x] A chave fica só no Keychain e nunca aparece em log, mensagem de erro, preferências, arquivo nem no `dump-state`, que diz só `hasKey`.
- [x] **Testar conexão** manda um texto inventado, nunca o de uma reunião nem áudio, e diz se funcionou ou o motivo.
- [x] A organização pela API segue a esteira do ticket 24: partes numa reunião longa, conferência da resposta, troca do `.md` com `organizado: true`, **Tentar de novo**, recuperação depois de `kill -9` e nova organização ao salvar a revisão.
- [x] Chave recusada, conta sem crédito ou limite, servidor ocupado, tempo esgotado, sem rede e resposta recusada ou cortada deixam o `.md` da transcrição, e o painel diz o motivo com **Tentar de novo** ou **Entendi**.
- [x] Testes com um servidor falso (`URLProtocol`) e um roteiro no app falso, numa cópia isolada.
- [ ] Arquivo gerado num caso real com conteúdo de teste. **É do Kauan:** salvar a chave em Configurações › Arquivos e rodar `docs/evidencias/21/verificar-real.sh --gastar-a-api` (menos de US$ 0,05).

**Evidência.** Em `docs/evidencias/21/`: o fluxo falso de ponta a ponta, as capturas de Configurações e do painel, os testes e o roteiro do caso real.
