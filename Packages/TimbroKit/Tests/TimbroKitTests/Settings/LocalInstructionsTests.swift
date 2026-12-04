import Foundation
import Testing

@testable import TimbroKit

@Suite("Instruções do modo Local")
struct LocalInstructionsTests {
  @Test("o padrão é português do Brasil, sem nome, sem termos e com horário em cada fala")
  func defaults() {
    let instructions = LocalInstructions()
    #expect(instructions.language == "pt-BR")
    #expect(instructions.locale.identifier(.bcp47) == "pt-BR")
    #expect(instructions.userName == nil)
    #expect(instructions.vocabulary.isEmpty)
    #expect(instructions.format.timestamps)
    #expect(instructions.guidance.isEmpty)
    #expect(instructions.extraSections.isEmpty)
  }

  @Test("um nome só com espaços vale como nome nenhum, e o nome sai aparado")
  func ownName() {
    #expect(LocalInstructions(ownName: "   ").userName == nil)
    #expect(LocalInstructions(ownName: "  Kauan \n").userName == "Kauan")
  }

  @Test("o vocabulário sai limpo, sem repetição (sem distinguir maiúsculas) e dentro dos limites")
  func vocabulary() {
    let long = String(repeating: "a", count: 200)
    let instructions = LocalInstructions(
      terms: ["  Timbro ", "timbro", "Segundo   Cérebro", "", "   ", long])
    #expect(
      instructions.vocabulary == ["Timbro", "Segundo Cérebro", String(repeating: "a", count: 80)])

    let many = LocalInstructions(terms: (1...150).map { "termo \($0)" })
    #expect(many.vocabulary.count == 100)
    #expect(many.vocabulary.first == "termo 1")
  }

  @Test("o campo de termos quebra por linha, vírgula e ponto e vírgula")
  func termsFromText() {
    #expect(
      LocalInstructions.terms(from: "Timbro, Bernardo\nSegundo Cérebro;FluidAudio")
        == ["Timbro", " Bernardo", "Segundo Cérebro", "FluidAudio"])
    #expect(LocalInstructions.terms(from: "").isEmpty)
    #expect(LocalInstructions(terms: ["a", "b"]).termsText == "a\nb")
  }

  @Test("um manifesto de antes de existir um campo continua legível, com o padrão no lugar")
  func decodesMissingKeys() throws {
    let partial = try JSONDecoder().decode(
      LocalInstructions.self, from: Data(#"{"ownName":"Kauan"}"#.utf8))
    #expect(partial == LocalInstructions(ownName: "Kauan"))

    let empty = try JSONDecoder().decode(LocalInstructions.self, from: Data("{}".utf8))
    #expect(empty == LocalInstructions())
  }

  @Test("ida e volta pelo JSON mantém tudo")
  func roundTrip() throws {
    let instructions = LocalInstructions(
      language: "en-US", ownName: "Kauan", terms: ["Timbro", "Bernardo"],
      format: MarkdownFormat(timestamps: false), guidance: "Destaque riscos.",
      extraSections: ["Riscos", "Perguntas em aberto"])
    let data = try JSONEncoder().encode(instructions)
    #expect(try JSONDecoder().decode(LocalInstructions.self, from: data) == instructions)
  }

  // MARK: Motor de transcrição (ticket 23)

  @Test("o motor padrão é a Apple: o Parakeet só vale se a pessoa escolher")
  func defaultEngineIsApple() {
    #expect(LocalInstructions().engine == .apple)
    #expect(TranscriptionEngine.default == .apple)
    #expect(TranscriptionEngine.apple.usesLanguage)
    #expect(!TranscriptionEngine.parakeet.usesLanguage)
    #expect(TranscriptionEngine.parakeet.name == "Parakeet Ultra")
  }

  @Test("o motor vai e volta pelo JSON, junto com o resto")
  func engineRoundTrip() throws {
    let instructions = LocalInstructions(
      language: "en-US", ownName: "Kauan", terms: ["Timbro"], engine: .parakeet)
    let data = try JSONEncoder().encode(instructions)
    let decoded = try JSONDecoder().decode(LocalInstructions.self, from: data)
    #expect(decoded == instructions)
    #expect(decoded.engine == .parakeet)
  }

  @Test("um manifesto de antes do motor existir lê como Apple, e um motor desconhecido também")
  func legacyAndUnknownEngine() throws {
    let legacy = try JSONDecoder().decode(
      LocalInstructions.self, from: Data(#"{"language":"pt-BR","ownName":"Kauan"}"#.utf8))
    #expect(legacy.engine == .apple)

    let unknown = try JSONDecoder().decode(
      LocalInstructions.self, from: Data(#"{"engine":"whisper-do-futuro"}"#.utf8))
    #expect(unknown.engine == .apple)
  }

  // MARK: Modelo do Parakeet (ticket 31)

  @Test("o modelo do Parakeet vai e volta pelo JSON; antes dele, ou desconhecido, fica em branco")
  func parakeetModelRoundTrip() throws {
    var instructions = LocalInstructions(engine: .parakeet)
    #expect(instructions.parakeetModel == nil)
    instructions.parakeetModel = .v3
    let data = try JSONEncoder().encode(instructions)
    #expect(try JSONDecoder().decode(LocalInstructions.self, from: data) == instructions)

    let legacy = try JSONDecoder().decode(
      LocalInstructions.self, from: Data(#"{"engine":"parakeet"}"#.utf8))
    #expect(legacy.parakeetModel == nil)
    let unknown = try JSONDecoder().decode(
      LocalInstructions.self, from: Data(#"{"engine":"parakeet","parakeetModel":"v9"}"#.utf8))
    #expect(unknown.parakeetModel == nil)
  }
}
