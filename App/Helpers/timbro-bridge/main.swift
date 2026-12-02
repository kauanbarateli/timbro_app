import Foundation
import TimbroKit

// timbro-bridge: o host de Native Messaging do Timbro (especificação, 8.1 e 8.7).
//
// O Firefox abre este executável e fala com ele por stdin e stdout. Ele repassa os quadros ao app
// pelo socket em ~/Library/Application Support/Timbro/ponte.sock e devolve o que o app responde.
// Sem o app, responde `app_closed`. Não guarda estado nem escreve nada em disco.
//
// Nunca coloque o executável em Desktop, Documentos ou Downloads: o macOS segura o processo à
// espera de uma permissão que ninguém vê. `make install-host` o copia para
// ~/Library/Application Support/Timbro/bin/.
exit(BridgeRelay().run())
