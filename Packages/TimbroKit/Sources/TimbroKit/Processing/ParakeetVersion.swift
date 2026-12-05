/// O modelo do Parakeet que faz o texto (ticket 31). O app baixa o Ultra; o v3 é o de quem o baixou
/// antes (ticket 23) e segue em uso até o Ultra chegar. A sessão congela, ao iniciar, qual deles vai
/// usar até o fim.
public enum ParakeetVersion: String, Codable, Sendable {
  case v3
  case ultra
}

/// Um motor Parakeet, que tem mais de um modelo ao longo do tempo.
public protocol ParakeetTranscribing: Transcriber {
  /// O modelo que uma gravação que começa agora congela.
  var versionForNewRecording: ParakeetVersion { get }
  /// O modelo que está no disco e pode ouvir agora, ou `nil` sem nenhum.
  var installedVersion: ParakeetVersion? { get }
}
