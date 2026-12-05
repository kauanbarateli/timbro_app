import Foundation
import FoundationModels

/// O modelo de linguagem do próprio Mac (Foundation Models, o do Apple Intelligence): sem rede,
/// sem chave e sem custo. Cada trecho abre uma conversa nova, para um não pesar no outro.
public struct AppleCleanupModel: CleanupModel {
  public var prompt: CleanupPrompt
  /// Guardas próprias para transformar texto: uma reunião fala de tudo.
  public var permissive: Bool
  public var timeout: Duration

  public init(
    prompt: CleanupPrompt = .standard, permissive: Bool = true, timeout: Duration = .seconds(30)
  ) {
    self.prompt = prompt
    self.permissive = permissive
    self.timeout = timeout
  }

  private var model: SystemLanguageModel {
    permissive
      ? SystemLanguageModel(guardrails: .permissiveContentTransformations) : .default
  }

  public func availability(for locale: Locale) -> CleanupAvailability {
    let model = model
    switch model.availability {
    case .available:
      // O pedido e a conferência foram escritos e medidos em português.
      let isPortuguese = locale.language.languageCode?.identifier == "pt"
      return isPortuguese && model.supportsLocale(locale) ? .available : .languageUnsupported
    case .unavailable(.deviceNotEligible): return .deviceNotEligible
    case .unavailable(.appleIntelligenceNotEnabled): return .intelligenceOff
    case .unavailable(.modelNotReady): return .modelNotReady
    default: return .unavailable
    }
  }

  public func clean(_ text: String) async throws -> String {
    let session = session()
    // Um trecho limpo é mais curto que o original: o limite só barra uma resposta que desandou.
    let options = GenerationOptions(
      samplingMode: .greedy, maximumResponseTokens: text.count / 2 + 80)
    return try await withDeadline(timeout) {
      try await session.respond(to: text, options: options).content
    }
  }

  private func session() -> LanguageModelSession {
    guard prompt.style == .turns, !prompt.examples.isEmpty else {
      return LanguageModelSession(model: model, instructions: prompt.composedInstructions)
    }
    func segments(_ text: String) -> [Transcript.Segment] { [.text(.init(content: text))] }
    var entries: [Transcript.Entry] = [
      .instructions(.init(segments: segments(prompt.instructions), toolDefinitions: []))
    ]
    for example in prompt.examples {
      entries.append(.prompt(.init(segments: segments(example.input))))
      entries.append(.response(.init(assetIDs: [], segments: segments(example.output))))
    }
    return LanguageModelSession(model: model, transcript: Transcript(entries: entries))
  }
}

/// O modelo não respondeu no prazo.
public struct CleanupTimeout: Error {}

/// Espera `work` no máximo `limit`. Passado o prazo, volta sem esperar o trabalho terminar, para
/// um modelo preso não segurar a fila.
func withDeadline<Value: Sendable>(
  _ limit: Duration, _ work: @escaping @Sendable () async throws -> Value
) async throws -> Value {
  let race = Race<Value>()
  let task = Task { await race.finish(with: Result { try await work() }) }
  let timer = Task {
    try? await Task.sleep(for: limit)
    if !Task.isCancelled { await race.finish(with: .failure(CleanupTimeout())) }
  }
  defer {
    task.cancel()
    timer.cancel()
  }
  return try await withTaskCancellationHandler {
    try await race.value()
  } onCancel: {
    task.cancel()
    Task { await race.finish(with: .failure(CancellationError())) }
  }
}

/// O primeiro resultado que chega ganha; os outros são ignorados.
private actor Race<Value: Sendable> {
  private var result: Result<Value, any Error>?
  private var waiter: CheckedContinuation<Value, any Error>?

  func finish(with result: Result<Value, any Error>) {
    guard self.result == nil else { return }
    self.result = result
    waiter?.resume(with: result)
    waiter = nil
  }

  func value() async throws -> Value {
    if let result { return try result.get() }
    return try await withCheckedThrowingContinuation { waiter = $0 }
  }
}
