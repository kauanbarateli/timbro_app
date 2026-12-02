# 15 · Instalação persistente

**Status:** feito, menos o que só você faz: criar as chaves da AMO, assinar, instalar o XPI no seu Firefox, rodar `make install`, reiniciar o Firefox e o Mac e a captura do `about:addons` (último critério e a evidência). O instalador, a assinatura e a ponte reconhecendo `/Applications` foram feitos e testados num destino descartável. Roteiro de nove passos em [docs/evidencias/15/README.md](../evidencias/15/README.md).

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** `make install` coloca o Timbro em `/Applications` e registra a ponte apontando para lá. O XPI do Firefox é assinado como não listado com `web-ext sign` e as suas chaves AMO. A instalação sobrevive a reiniciar o Firefox e o Mac. **Remover** limpa o registro.

**Bloqueado por.** 11, 12. **Trilha 3 · HITL · 0,5 dia.** **Toca:** Makefile, scripts de instalação, manifesto da extensão.

- [x] As chaves AMO ficam em variáveis de ambiente locais, fora do git e dos logs. O script só lê `AMO_JWT_ISSUER` e `AMO_JWT_SECRET` do ambiente, não as passa por argumento e filtra a saída do `web-ext` (`Extension/test/release-scripts.test.ts`, com um servidor local no lugar da AMO). **Criar as chaves e colocá-las no ambiente é seu** (passo 1 do roteiro).
- [ ] Teste depois de reiniciar o Mac: vínculo funciona sem nenhum passo manual. Passos 3 a 8 do roteiro; só você roda.

**Evidência.** Lista de passos executados e captura do `about:addons`. O que já foi provado sem você (instalador e desinstalador num destino descartável, o app Release de verdade, o XPI sem assinatura, `make test`, `make lint`, `make build` e o e2e da ponte com o host de desenvolvimento) está em [docs/evidencias/15/](../evidencias/15/).
