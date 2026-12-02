# 15 · Instalação persistente

**Status:** a fazer

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** `make install` coloca o Timbro em `/Applications` e registra a ponte apontando para lá. O XPI do Firefox é assinado como não listado com `web-ext sign` e as suas chaves AMO. A instalação sobrevive a reiniciar o Firefox e o Mac. **Remover** limpa o registro.

**Bloqueado por.** 11, 12. **Trilha 3 · HITL · 0,5 dia.** **Toca:** Makefile, scripts de instalação, manifesto da extensão.

- [ ] As chaves AMO ficam em variáveis de ambiente locais, fora do git e dos logs. Você cria as chaves e as coloca.
- [ ] Teste depois de reiniciar o Mac: vínculo funciona sem nenhum passo manual.

**Evidência.** Lista de passos executados e captura do `about:addons`.
