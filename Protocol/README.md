# Protocol · contrato v1 da ponte

Fonte única dos testes Swift (ticket 11, ponte e Vínculo do app) e TypeScript (ticket 12, extensão). Descreve as mensagens da [especificação](../docs/ESPECIFICACAO.md), seções 8.2 e 8.3. Nasceu na Prova B (ticket 03) e **pode mudar com o que a prova mostrar**; as propostas estão no fim.

```bash
cd Protocol && pnpm install && pnpm test
```

## O que existe

| Arquivo | Para quê |
|---|---|
| `timbro-bridge.v1.schema.json` | JSON Schema (draft 2020-12). Descreve o que um **remetente conforme** envia. `$defs/fromExtension` e `$defs/fromApp` validam cada sentido. |
| `fixtures/messages/manifest.json` | Índice das fixtures de mensagem. Cada arquivo é a mensagem como trafega, sem envelope. |
| `fixtures/messages/valid/` | Mensagens conformes. Cobrem todos os tipos e todos os valores fechados da seção 8.2. |
| `fixtures/messages/invalid/` | Mensagens que o esquema recusa, com a regra quebrada (`rule`) e o motivo (`note`) no manifesto. |
| `fixtures/scenarios/` | Comportamento do app, com estado, para as regras 1 a 7 da seção 8.3. |
| `fixtures/framing.json` | Enquadramento: quadros partidos, limite de 64 KB, fim de conexão no meio. |
| `test/` | `pnpm test` valida as fixtures contra o esquema, roda os cenários num modelo de referência e confere o enquadramento. |

## Duas camadas, de propósito

1. **Conformidade (esquema).** O que o remetente envia. A extensão já corta nomes em 100 caracteres e legendas em 500 antes de enviar. Uma legenda de 501 caracteres é **inválida** no esquema.
2. **Tolerância (cenários).** O que o app faz quando recebe algo fora disso. O mesmo texto de 501 caracteres, recebido pelo app, **é cortado em 500 e aceito** (regra 6). Por isso o decodificador do app em Swift deve decodificar com folga e normalizar depois, e não recusar pelo esquema.

As fixtures inválidas que o app tolera apontam para o cenário no campo `note`.

## Como consumir as fixtures de mensagem

Leia `fixtures/messages/manifest.json`. Cada entrada tem `id`, `file`, `direction` (`extension_to_app` ou `app_to_extension`), `expect` (`valid` ou `invalid`), `rule` e `note` nas inválidas, e `parse: false` quando o arquivo nem é JSON. Em Swift, o teste decodifica cada `valid` e confere que cada `invalid` é recusada pelo decodificador estrito. Em TypeScript, o teste valida com o esquema.

## Formato de um cenário

```json
{
  "id": "regra-4-seq-repetido-ou-menor",
  "rule": "8.3-4",
  "basis": "spec",
  "description": "…",
  "app": {
    "state": "recording",
    "sessionId": "7f9c2e1a-…",
    "sessionStartedAt": 1764612000000,
    "captionText": true,
    "pauses": [{ "start": 1764612020000, "end": null }],
    "link": { "linkId": "6f1d2c3a-…", "lastSeq": 0 }
  },
  "steps": [
    { "at": 1764612001000, "send": { "…": "mensagem recebida" },
      "replies": [ "mensagens enviadas à extensão, na ordem" ],
      "accepted": [ "sinais acrescentados à sessão neste passo" ],
      "dropped": "motivo, quando descartada" },
    { "at": 1764612020000, "event": "pause", "replies": [ { "v": 1, "type": "collect", "linkId": "…", "enabled": false } ], "accepted": [] }
  ]
}
```

- `app.state`: `idle`, `recording`, `paused` ou `processing`. Os tempos são relógio de parede em milissegundos (`at` é o `receivedAt`).
- `event`: o que acontece no app sem mensagem da extensão. `pause` e `resume` (o vínculo recebe `collect`), `end_session` (o vínculo recebe `link.revoked` com `session_ended`).
- `accepted`: cada sinal aceito com `seq`, `observedAt`, `receivedAt`, `timelineAt` (segundos da linha do tempo, descontadas as pausas, seção 8.4) e os campos já normalizados (`kind`, `name`, `state`, `text` ou `names`). Compare `timelineAt` com tolerância de 1 µs.
- `dropped`: motivo do descarte. Os valores são `version`, `no_session`, `link_mismatch`, `session_mismatch`, `seq_not_increasing`, `paused`, `in_pause`, `invalid_name`, `rate_limited` e `malformed`. A implementação pode expô-los só no log; o teste que exige o motivo é opcional. O que é obrigatório é `replies` e `accepted`.
- `basis`: `spec` quando o comportamento está escrito na especificação, `proposta` quando a especificação não diz e o cenário fixa uma escolha. **Os cenários `proposta` são decisões a confirmar**, listadas abaixo.

## Interpretações e propostas

A especificação deixa estes pontos em aberto. Os cenários fixam a escolha mais simples, e o ticket 11 confirma ou ajusta.

| # | Ponto | Escolha nos cenários |
|---|---|---|
| P1 | O que conta como "caractere" nos limites de 100 e 500 | Ponto de código Unicode (`[...texto].length` em JS, `unicodeScalars.count` em Swift). Grafema e unidade UTF-16 dão números diferentes para emoji. |
| P2 | Nome fora de 1 a 100 depois da normalização | O sinal é descartado (`invalid_name`). Em `participants`, só o item sai da lista. |
| P3 | Mais de 100 itens em `names` | Ficam os 100 primeiros. |
| P4 | Caractere de controle no meio do nome | Removido, sem trocar por espaço. `\n` e `\t` dentro do nome não têm cenário: a extensão colapsa espaços antes de enviar. |
| P5 | `captionText` falso e `text` presente | O app guarda o sinal sem o texto. |
| P6 | `link.request` repetido com o mesmo `linkId` | Novo `link.ack`, sem `link.revoked`, `lastSeq` preservado. |
| P7 | `link.request` com a sessão pausada | Aceito, com `collect: false`. |
| P8 | Mensagem sem `v`, de tipo desconhecido ou sem campos obrigatórios | Ignorada e registrada no log, sem resposta. |
| P9 | Janela da regra 7 | Deslizante, por `receivedAt`, sobre os sinais que passaram nas regras 3 a 6. |
| P10 | `link.reject` a uma mensagem sem `linkId` | `linkId: null`. |
| P11 | Quando o app envia `status` | Só como resposta a `hello`. A especificação não define quando mais. Sem `status` a cada mudança de estado, o popup só aprende que a gravação começou ao reabrir. **Decidido em 02/12/2026: o app envia `status` também a cada mudança de estado.** |
| P12 | Códigos de `bridge.error` | Só `app_closed`. Mensagem acima de 64 KB e quadro inválido precisam de um destino. **Decidido em 02/12/2026: `frame_too_large` e `bad_frame` entram no esquema.** |
| P13 | Como a extensão sabe de onde vem o áudio da reunião | `status.sourceBrowser` (`firefox`, `chrome` ou `chromium`), opcional: presente só com a sessão gravando ou pausada e a origem num desses navegadores. Ausente com só o microfone, com outro app ou sem sessão. Nunca vai `null`. **Decidido em 02/12/2026, com o vínculo automático (D8).** |
