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
      format: MarkdownFormat(timestamps: false))
    let data = try JSONEncoder().encode(instructions)
    #expect(try JSONDecoder().decode(LocalInstructions.self, from: data) == instructions)
  }
}
