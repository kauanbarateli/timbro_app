# 20 · Chrome e Chromium

**Status:** feito, menos o roteiro nos navegadores de verdade

> Começado em 02/12/2026 a pedido do Kauan, antes de o ticket 16 (piloto), que o bloqueia, terminar.

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** Build MV3 com service worker e ID estável por `key`, manifestos do host nos diretórios do Chrome e do Chromium e o mesmo roteiro de vínculo, recarga e reconexão. Versões testadas anotadas.

**Bloqueado por.** 16. **Trilha 3 · HITL · 1 dia.** **Toca:** Extensão (manifestos e build), instalação da ponte.

- [ ] Você instala o Chrome e o Chromium. (Pendente: é do Kauan, e nenhum está instalado.)
- [ ] Extensão carregada sem empacotar, persistente no modo de desenvolvedor. (Pendente: precisa do navegador. O pacote, a `key` que fixa o ID e o passo de reabrir o navegador estão no roteiro `verificar-navegador.mjs`.)
- [x] Testes de contrato iguais aos do Firefox. O contrato v1 e o pacote empacotado rodam como Firefox, Chrome e Chromium, com o service worker que adormece e acorda (`Extension/test/built-extension.test.ts`).

**Evidência.** Versões testadas e resultado do roteiro por navegador.

**Entrega (02/12).** [Evidência](../evidencias/20/README.md).

- Build MV3 do Chrome e do Chromium do mesmo código, com service worker e o ID `iheikmjgdpnljaikoanlfnlngmmhdglk`.
- Ponte registrada no Chrome e no Chromium pelo app (Configurações › Integrações, com o estado de cada navegador) e por `make install-host` e `make install`.
- `make ext-package` e `make release` geram o zip para carregar sem compactação; o `versao.json` ganha `extensaoChrome`.
- Verificado sem navegador, com o app e a ponte de verdade: vínculo, recarga, queda da ponte e service worker adormecido (28 de 28).
- **Versões de navegador testadas: nenhuma.** O roteiro anota a versão de cada um quando o Kauan o rodar.
