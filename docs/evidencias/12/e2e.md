# Integração da extensão com o host de prova (ticket 12)

Execução: 2026-12-02T03:19:29.820Z · Firefox Mozilla Firefox 161.0 · extensão temporária `timbro@kauanbarateli`

31 de 31 verificações passaram.

| | Verificação | Detalhe |
|---|---|---|
| ✓ | A extensão temporária carregou com o id timbro@kauanbarateli | {"version":"0.1.0","name":"Timbro"} |
| ✓ | Handshake: hello → status deixa o popup em 'Pronto para vincular.' | botão: Vincular esta aba |
| ✓ | O host recebeu o hello com browser=firefox e a versão da extensão | {"v":1,"type":"hello","browser":"firefox","extensionVersion":"0.1.0"} |
| ✓ | Vincular esta aba → link.request (código, aba, observedAt) → link.ack → 'Vinculada' | Vinculada à gravação · 0 sinais enviados |
| ✓ | O ícone da barra ganha o selo na aba vinculada |  |
| ✓ | O script de conteúdo está na página do Meet (permissão de host valendo) e fica inerte |  |
| ✓ | Recarregar a aba mantém 'Vinculada', sem clique |  |
| ✓ | Recarregar não pede link.request de novo nem manda link.close |  |
| ✓ | O selo volta depois da recarga |  |
| ✓ | Com o idle em 5 s, a porta nativa aberta mantém o background vivo: nenhuma reconexão em 32 s | starts 1→1 |
| ✓ | O ping periódico saiu (25 s) e o pong chegou | pings 0→1 |
| ✓ | Continua 'Vinculada' |  |
| ✓ | O host cai, o popup mostra a queda e volta sozinho para 'Vinculada' | sequência: vinculada → desconectado → vinculada |
| ✓ | A retomada repete o link.request com o MESMO linkId | 1 pedido(s) |
| ✓ | Foi um segundo host: o primeiro morreu e o Firefox abriu outro |  |
| ✓ | collect enabled=false → 'Gravação pausada. Sinais suspensos.' |  |
| ✓ | collect enabled=true → volta a 'Vinculada' |  |
| ✓ | link.revoked → o popup volta a 'Pronto' e o selo some |  |
| ✓ | Desvincular → link.close reason=user | {"v":1,"type":"link.close","linkId":"816e6bf8-820b-4ead-ad04-158c02e92d07","reason":"user"} |
| ✓ | Navegar para fora da reunião → link.close reason=navigated | {"v":1,"type":"link.close","linkId":"b0776f8c-20b2-40db-a2a5-ef198560c6da","reason":"navigated"} |
| ✓ | Sem vínculo, a aba volta a 'Pronto' |  |
| ✓ | Com outra aba vinculada, esta mostra 'Vinculada em outra aba' |  |
| ✓ | Vincular aqui move o vínculo: novo link.request para a segunda reunião | xyz-wxyz-abc |
| ✓ | A primeira aba perdeu o vínculo |  |
| ✓ | Fechar a aba vinculada → link.close reason=tab_closed | aba 3 |
| ✓ | Fora do Meet: 'Abra uma reunião do Meet.' e nenhum botão |  |
| ✓ | App ocioso → 'Inicie a gravação no Timbro para vincular.' |  |
| ✓ | bridge.error app_closed → 'Abra o Timbro.' |  |
| ✓ | Sem clique: quando o app abre, o hello repetido leva de volta a 'Pronto' (até 5 s) |  |
| ✓ | Sem manifesto → 'Instale a ponte em Timbro › Configurações › Integrações.' com Reconectar |  |
| ✓ | Com o manifesto de volta, Reconectar leva a 'Pronto' |  |
