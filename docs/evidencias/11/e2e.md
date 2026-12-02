# E2E da ponte e do vínculo (ticket 11)

Execução: 2026-12-02T04:09:10.083Z · macOS 27.2.1 · Firefox Mozilla Firefox 161.0

O app é o build Debug com `--fake-session` (microfone, transcrição e pastas falsos); a ponte é o `timbro-bridge` que o `make install-host` copiou; o socket é um caminho temporário, só deste teste (`TIMBRO_BRIDGE_SOCKET`). Nomes e legendas são sintéticos, e o código da reunião é falso.

**49 de 49 verificações passaram.**


## A · Cliente de Native Messaging, app e ponte instalada

| | Verificação | Detalhe |
|---|---|---|
| ✓ | O socket da ponte existe com permissão 0600 | modo 600 |
| ✓ | hello com o app aberto e sem gravação → status idle, sem sessão e sem vínculo | {"app":"idle","linkId":null,"sessionId":null,"type":"status","v":1} |
| ✓ | link.request sem gravação → link.reject no_session | {"linkId":"6c937b9a-2e02-4884-b3ef-c6a4f5fc1af8","reason":"no_session","type":"link.reject","v":1} |
| ✓ | Iniciar a gravação no app → status recording com o id da sessão, sem pedir nada | {"app":"recording","linkId":null,"sessionId":"ef270a63-2d74-41a2-a1c7-d17af546d9a2","type":"status","v":1} |
| ✓ | link.request na gravação → link.ack com a sessão, collect e captionText ligados | {"captionText":true,"collect":true,"linkId":"6c937b9a-2e02-4884-b3ef-c6a4f5fc1af8","sessionId":"ef270a63-2d74-41a2-a1c7-d17af546d9a2","type":"link.ack","v":1} |
| ✓ | O painel passa a dizer "Meet vinculado · Firefox" | linked(Optional(TimbroKit.BrowserKind.firefox)) → Meet vinculado · Firefox |
| ✓ | Sinais speaking, caption e participants em ordem entram na sessão | 4 sinais |
| ✓ | seq repetido ou menor e linkId de outro vínculo são descartados | 4 sinais |
| ✓ | Pausar → collect enabled=false para o vínculo | {"enabled":false,"linkId":"6c937b9a-2e02-4884-b3ef-c6a4f5fc1af8","type":"collect","v":1} |
| ✓ | Pausar → status paused | {"app":"paused","linkId":"6c937b9a-2e02-4884-b3ef-c6a4f5fc1af8","sessionId":"ef270a63-2d74-41a2-a1c7-d17af546d9a2","type":"status","v":1} |
| ✓ | Sinal enviado durante a pausa é descartado | 4 sinais |
| ✓ | Retomar → collect enabled=true | {"enabled":true,"linkId":"6c937b9a-2e02-4884-b3ef-c6a4f5fc1af8","type":"collect","v":1} |
| ✓ | Depois de retomar, os sinais voltam a entrar | 5 sinais |
| ✓ | Outra aba vincula → o vínculo antigo recebe link.revoked relinked_elsewhere | {"linkId":"6c937b9a-2e02-4884-b3ef-c6a4f5fc1af8","reason":"relinked_elsewhere","type":"link.revoked","v":1} |
| ✓ | O segundo cliente fecha: o painel perde a extensão (o vínculo espera pelo mesmo linkId) |  |
| ✓ | A extensão volta com o MESMO linkId → o app aceita e o painel volta a "Meet vinculado" |  |
| ✓ | link.close tab_closed → o painel volta a "Sem extensão" | Sem extensão |
| ✓ | Encerrar a gravação → link.revoked session_ended | {"linkId":"4e8e7d2d-6211-4443-abd5-205ce489cc09","reason":"session_ended","type":"link.revoked","v":1} |
| ✓ | Encerrar a gravação → status processing sem vínculo | {"app":"processing","linkId":null,"sessionId":"ef270a63-2d74-41a2-a1c7-d17af546d9a2","type":"status","v":1} |
| ✓ | Depois de encerrar o painel não mostra vínculo |  |
| ✓ | Salvo e fechado → status idle | {"app":"idle","linkId":null,"sessionId":null,"type":"status","v":1} |
| ✓ | Quadro que não é objeto JSON → bridge.error bad_frame, e a ponte continua |  |
| ✓ | …e responde ao ping seguinte |  |
| ✓ | Quadro de 70 KB → bridge.error frame_too_large e a ponte encerra | saída {"code":1,"signal":null} |
| ✓ | O socket ficou no disco depois do app cair (para provar a substituição) |  |
| ✓ | Com o app fechado, a ponte responde bridge.error app_closed | {"code":"app_closed","type":"bridge.error","v":1} |
| ✓ | O app reabre sobre o socket velho e a mesma ponte volta a falar com ele | {"app":"idle","linkId":null,"sessionId":null,"type":"status","v":1} |
| ✓ | O socket novo mantém a permissão 0600 |  |

## B · Extensão real no Firefox, app e ponte instalada

| | Verificação | Detalhe |
|---|---|---|
| ✓ | A extensão temporária carregou com o id timbro@kauanbarateli | {"version":"0.1.0","name":"Timbro"} |
| ✓ | Com o app aberto e ocioso, o hello da extensão volta como status idle: "Inicie a gravação no Timbro para vincular." | Inicie a gravação no Timbro para vincular. |
| ✓ | O Firefox abriu o timbro-bridge instalado (Application Support), um só processo | pid 96091 |
| ✓ | O painel segue sem vínculo | Sem extensão |
| ✓ | Iniciar a gravação no app → o popup vira "Pronto para vincular." sem recarregar nada | Pronto para vincular. |
| ✓ | Vincular esta aba → link.ack → "Vinculada" no popup e "Meet vinculado · Firefox" no painel | Vinculada à gravação · 0 sinais enviados · Meet vinculado · Firefox |
| ✓ | Recarregar a aba mantém o vínculo, no popup e no app | vinculada · linked(Optional(TimbroKit.BrowserKind.firefox)) |
| ✓ | Pausar → collect=false chega à extensão: "Gravação pausada. Sinais suspensos." | Gravação pausada. Sinais suspensos. |
| ✓ | Retomar → collect=true: volta a "Vinculada" |  |
| ✓ | O vínculo no app atravessou a pausa |  |
| ✓ | A ponte cai e o popup volta sozinho para "Vinculada" | sequência: vinculada → desconectado → vinculada |
| ✓ | O app readotou o vínculo (mesmo linkId) por uma ponte nova | pid 96091 → 96175 |
| ✓ | Desvincular no popup → o painel volta a "Sem extensão" |  |
| ✓ | Navegar para fora da reunião → link.close navigated: o painel volta a "Sem extensão" |  |
| ✓ | Com outra aba vinculada, esta mostra "Vinculada em outra aba" |  |
| ✓ | Vincular na segunda aba move o vínculo no app, sem ficar sem extensão |  |
| ✓ | Fechar a aba vinculada → link.close tab_closed: o painel volta a "Sem extensão" |  |
| ✓ | Encerrar a gravação → link.revoked session_ended: o popup perde o vínculo e o painel volta a "Sem extensão" | sem-gravacao · Sem extensão |
| ✓ | Com o app fechado, o popup mostra "Abra o Timbro." e nenhum botão | Abra o Timbro. |
| ✓ | O app reabre e a extensão volta sozinha (o hello se repete a cada 5 s): "Inicie a gravação…" | Inicie a gravação no Timbro para vincular. |
| ✓ | Nova gravação, novo vínculo no app reaberto |  |
