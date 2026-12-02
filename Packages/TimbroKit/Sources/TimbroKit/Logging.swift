import os

/// Nomes, textos e caminhos só vão ao log como dados privados.
enum Log {
  static let session = Logger(subsystem: "com.kauanbarateli.timbro", category: "session")
  static let mcp = Logger(subsystem: "com.kauanbarateli.timbro", category: "mcp")
}
