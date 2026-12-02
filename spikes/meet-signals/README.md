# spikes/meet-signals · Prova B

Descartável. Responde à pergunta da Prova B ([PROVAS.md](../../docs/PROVAS.md#prova-b--identificação)): que sinais de quem está falando o Meet expõe a uma extensão do Firefox, com que precisão, cobertura e atraso, e se a ponte Native Messaging funciona com um host Swift. Resultados em [`docs/provas/RESULTADOS-B.md`](../../docs/provas/RESULTADOS-B.md). Para rodar as calls, siga o [ROTEIRO.md](ROTEIRO.md).

## O que tem aqui

| Pasta | O quê |
|---|---|
| `extension/` | Extensão MV3 de prova, TypeScript compilado com esbuild para `extension/dist`. Id `timbro-spike@kauanbarateli`. |
| `extension/src/adapter.ts` | **Único** lugar que conhece o DOM do Meet. Seletores defensivos, trocáveis com as amostras. |
| `extension/src/contract.ts` | Monta as mensagens do contrato v1 ([`Protocol/`](../../Protocol/)). |
| `extension/src/anonymize.ts` | Amostra do DOM com nomes, e-mails, links e legendas trocados por marcadores. |
| `host/` | Pacote Swift `timbro-spike-host`: quadros de Native Messaging, gravação em `~/TimbroProvas/B/<cenário>/`, modos `normal`, `idle` e `app_closed`. |
| `score/` | Pontuação: cobertura, precisão e atraso por tipo de sinal. `derivar` monta a referência a partir da Prova A. |
| `scripts/` | `install-host.sh`, `uninstall-host.sh`, `b1.mjs` (B1 automático), `marionette.mjs`, `build.mjs`. |
| `test/` | Contrato, adaptador (contra um Meet falso em jsdom), anonimização, estados do popup e o host de verdade. |

## Comandos

```bash
pnpm install
```

```bash
pnpm test
```

```bash
pnpm typecheck
```

```bash
pnpm build
```

Teste do host em Swift, com o Xcode certo:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

```bash
pnpm host:test
```

`scripts/install-host.sh` compila o host, copia o binário para `~/Library/Application Support/Timbro/spike/` (fora de Desktop, Documentos e Downloads, de propósito: ver os resultados do B1) e registra o manifesto em `~/Library/Application Support/Mozilla/NativeMessagingHosts/`, com `allowed_extensions` restrito à extensão de prova.

## Como os dados fluem

```text
Meet (DOM) → content script → background → porta nativa → timbro-spike-host → ~/TimbroProvas/B/<cenário>/sinais.jsonl
                                                               └→ host.jsonl, dom/, trace/
```

- **`sinais.jsonl`** guarda só o que a extensão envia, uma linha por mensagem: `{"receivedAt":N,"message":{…}}`. `receivedAt` é o relógio do host.
- Campos da prova ficam sob a chave **`x`** (`src`, `pid`, `self`, `vis`, `full`) e as mensagens `diag`, `dom.sample`, `dom.trace` ficam fora do contrato v1. Os testes tiram o `x` antes de validar contra o esquema.
- **Cenário:** o seletor do popup manda. A extensão repete o cenário ao host a cada conexão.
- **Controle do host:** `timbro-spike-host cenario|modo|push|estado`. `modo` troca entre `normal`, `idle` e `app_closed` sem reiniciar. `push '<json>'` entrega uma mensagem à extensão (por exemplo, `collect` ou `link.revoked`).

## Privacidade

Áudio, transcrição e sinais de reuniões reais nunca vão para o git (AGENTS.md). `sinais.jsonl` está no `.gitignore`. Amostras de DOM só entram em `fixtures/dom/` depois de revisadas à mão. Nomes e textos de legenda aparecem em `sinais.jsonl` porque a prova precisa deles; o arquivo fica em `~/TimbroProvas/`.

## Limites desta prova

- O B1 roda sem call. Tudo o que depende do DOM real do Meet (seletores, atraso, precisão) só existe depois das calls.
- A extensão é temporária e não é a extensão do produto (ticket 12). O contrato v1 em `Protocol/` é o que sobrevive.
