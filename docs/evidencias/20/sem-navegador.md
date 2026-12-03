# Ponte e extensão do Chrome sem navegador (ticket 20)

Execução: 2026-12-03T02:00:49.153Z · macOS 27.2.1 · Node v26.13.0

O `background.js` do pacote do Chrome roda num `node:vm` com uma API `chrome` de mentira; o `timbro-bridge` e o Timbro (build Debug, cópia isolada, `--fake-session`) são os de verdade. Nomes e código de reunião são inventados. Gerado por `sem-navegador.mjs`.

**28 de 28 verificações passaram.**


## Pacote do Chrome

| | Verificação | Detalhe |
|---|---|---|
| ✓ | O hello diz qual é o navegador, e o app responde pela ponte de verdade | hello.browser=chrome |
| ✓ | Configurações › Integrações mostra "Conectada · Chrome" |  |
| ✓ | Gravando o áudio do Firefox, a extensão não vincula sozinha | 0 pedidos |
| ✓ | Gravando o áudio do Chrome, a aba vincula sozinha | Meet vinculado · Chrome |
| ✓ | O popup recebe o vínculo por sendResponse |  |
| ✓ | Os sinais do script de conteúdo chegam à sessão do app | 0 → 2 |
| ✓ | Pausar e retomar no app chegam à extensão (collect) |  |
| ✓ | Recarregar a aba mantém o vínculo, sem pedido novo |  |
| ✓ | A ponte cai: a extensão reconecta sozinha, e o app devolve a ela o mesmo vínculo | 2 portas, 1 pedido de vínculo |
| ✓ | O service worker adormece: o app vê a extensão sair |  |
| ✓ | Um sinal da aba o acorda: reconecta, retoma o mesmo vínculo e não repete o seq | seq 1, 2, 3, 4, 101 |
| ✓ | O vínculo no app é o mesmo do começo | 1 pedido, um linkId |
| ✓ | Encerrar a gravação revoga o vínculo |  |
| ✓ | O service worker não registrou nenhum erro |  |

## Pacote do Chromium

| | Verificação | Detalhe |
|---|---|---|
| ✓ | O hello diz qual é o navegador, e o app responde pela ponte de verdade | hello.browser=chromium |
| ✓ | Configurações › Integrações mostra "Conectada · Chromium" |  |
| ✓ | Gravando o áudio do Firefox, a extensão não vincula sozinha | 0 pedidos |
| ✓ | Gravando o áudio do Chromium, a aba vincula sozinha | Meet vinculado · Chromium |
| ✓ | O popup recebe o vínculo por sendResponse |  |
| ✓ | Os sinais do script de conteúdo chegam à sessão do app | 0 → 2 |
| ✓ | Pausar e retomar no app chegam à extensão (collect) |  |
| ✓ | Recarregar a aba mantém o vínculo, sem pedido novo |  |
| ✓ | A ponte cai: a extensão reconecta sozinha, e o app devolve a ela o mesmo vínculo | 2 portas, 1 pedido de vínculo |
| ✓ | O service worker adormece: o app vê a extensão sair |  |
| ✓ | Um sinal da aba o acorda: reconecta, retoma o mesmo vínculo e não repete o seq | seq 1, 2, 3, 4, 101 |
| ✓ | O vínculo no app é o mesmo do começo | 1 pedido, um linkId |
| ✓ | Encerrar a gravação revoga o vínculo |  |
| ✓ | O service worker não registrou nenhum erro |  |
