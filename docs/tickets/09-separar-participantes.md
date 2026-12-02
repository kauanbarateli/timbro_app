# 09 · Separar participantes

**Status:** em andamento

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** A faixa remota é diarizada, e o `.md` mostra **Participante 1**, **2** e **3** estáveis por voz, numerados pela ordem da primeira fala. O motor escolhido no 04 entra no app. O painel de processamento mostra as etapas reais. Numa chamada individual, um campo permite informar o nome da outra pessoa.

**Bloqueado por.** 04, 06. **Trilha 1 · AFK + call · 1,5 dia.** **Toca:** Transcrição, Diarização, Atribuição (montagem), painel de processamento.

- [x] Teste com áudio sintético de 3 vozes do `say` gera 3 grupos. (`RealDiarizationTests`, opcional por variável de ambiente; `modelo-real.txt`)
- [ ] Deduplicação de eco do microfone, se a Prova A mostrou vazamento. (Espera o resultado da call da prova A.)
- [ ] Modelos baixados por ação explícita e funcionamento sem rede depois disso. (Botão **Baixar (21 MB)** no painel e funcionamento sem rede provados com o modelo em cache; falta o primeiro download real, no roteiro.)
- [ ] Call real de 3 pessoas com grupos separados, conferida por você.

**Evidência.** `.md` da call de teste e testes verdes. Em [`docs/evidencias/09/`](../evidencias/09/README.md): testes verdes, o modelo real e o roteiro da call de 3 pessoas, que ainda não foi feita.
