import Foundation
import TimbroKit

// timbro-mcp: o conector MCP do Timbro para o Claude (ticket 22).
//
// O Claude Desktop (extensão .mcpb) ou o Claude Code (`claude mcp add`) abrem este executável e
// falam com ele por stdin e stdout, uma mensagem JSON-RPC por linha. Ele só lê: lista, lê e busca
// os Markdown do Timbro na pasta de destino escolhida em Configurações › Arquivos. Não grava nada,
// não acessa a rede e não põe nada das reuniões em log. Na saída, só mensagens do protocolo.
let version =
  Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
exit(MCPServer(version: version) { ConnectorPreferences.destination() }.serve())
