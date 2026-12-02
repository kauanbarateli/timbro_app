import os

/// Nomes, textos de legenda, transcrições e caminhos só entram no log como `.private`.
enum Log {
  static let ui = Logger(subsystem: "com.kauanbarateli.timbro", category: "ui")
}
