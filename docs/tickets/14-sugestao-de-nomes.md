# 14 · Sugestão de nomes

**Status:** em andamento

Contexto: [especificação](../ESPECIFICACAO.md) · [provas](../PROVAS.md) · [backlog](../BACKLOG.md) · [glossário](../../CONTEXT.md) · [regras para agentes](../../AGENTS.md)

**O que entrega.** Depois do processamento, os grupos recebem sugestão quando a evidência passa o limiar. Os nomes sugeridos vão para o `.md` conforme **[Q2]**. A revisão mostra a origem da sugestão e oferece os participantes do Meet como opções.

**Bloqueado por.** 10, 13. **Trilha 1 · AFK · 1,5 dia.** **Toca:** Atribuição, Revisão (opções de nome).

- [x] Algoritmo da especificação, seção 9, com testes de tabela: homônimos, sobreposição, falas curtas e legenda atrasada.
- [ ] Teste de replay com os dados reais da Prova B medindo precisão e cobertura e travando regressão. *O teste e a pasta de cenário estão prontos e foram percorridos com reuniões sintéticas; falta rodá-lo com a gravação real.*
- [x] Atrasos, limiares e pesos numa estrutura de regras configurável.

**Evidência.** Saída do teste de replay com precisão, cobertura e número de falas.

**Estado.** Falta só o replay com a gravação real da Prova B (`TIMBRO_REPLAY_DIR`, como rodar em [docs/evidencias/14](../evidencias/14/README.md)); o ticket fica em andamento até lá. O replay sintético (72 grupos, 418 falas) dá precisão de 100% e cobertura de 70,8%, e **não é resultado da Prova B**.

O app também foi percorrido com sinais do Meet inventados (`session meet-signals`, modo falso): o nome aplicado entra no primeiro `.md`, a alternativa aparece só na revisão e não se aceita com Return. Sai de `docs/evidencias/14/verificar-fluxo.sh`, em [fluxo-com-falsos](../evidencias/14/fluxo-com-falsos/resultado.txt); é prova da costura, não da precisão do Meet.

Evidência: [docs/evidencias/14](../evidencias/14/README.md).
