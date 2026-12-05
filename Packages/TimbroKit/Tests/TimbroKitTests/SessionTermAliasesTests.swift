import Foundation
import Synchronization
import Testing

@testable import TimbroKit

/// As instruções que Configurações tem agora. O teste as muda no meio da gravação.
private final class ChangingTerms: Sendable {
  private let current: Mutex<[String]>
  init(_ terms: String) { current = Mutex(LocalInstructions.terms(from: terms)) }
  func set(_ terms: String) { current.withLock { $0 = LocalInstructions.terms(from: terms) } }
  var instructions: LocalInstructions { LocalInstructions(terms: current.withLock { $0 }) }
}

private let list = "Auralink (ouvido como Or Link, Aura Link)\nQuixaba"
private let heard: [Segment] = [
  Segment(start: 2.9, end: 5.4, text: "Hoje a pauta é o Or Link."),
  Segment(start: 9, end: 15, text: "O aura link e a Quixaba entram em dezembro."),
  Segment(start: 41.7, end: 44, text: "Pronto, é isso."),
]

/// A costura Configurações → Sessão → Markdown do **ouvido como** (ticket 37).
@MainActor
@Suite("Sessão: ouvido como")
struct SessionTermAliasesTests {
  private func bench(terms: String = list) throws -> Bench {
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: heard))
    bench.terms = LocalInstructions.terms(from: terms)
    return bench
  }

  private func record(_ session: Session, on bench: Bench) async {
    await session.start()
    bench.clock.advance(65)
    await session.stop()
  }

  private func savedDocument(_ bench: Bench) throws -> SessionDocument {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try decoder.decode(
      SessionDocument.self,
      from: Data(contentsOf: bench.sessionFolder.appending(path: "documento.json")))
  }

  @Test("a grafia errada vira o termo no .md e no documento, que guarda cada troca")
  func replacedInTheMarkdownAndTheDocument() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await record(session, on: bench)

    let markdown = try bench.exportedText()
    #expect(markdown.contains("Hoje a pauta é o Auralink."))
    #expect(markdown.contains("O Auralink e a Quixaba entram em dezembro."))
    #expect(!markdown.contains("Or Link"))
    let utterances = try savedDocument(bench).utterances
    #expect(
      utterances.map(\.replacements) == [
        [TermReplacement(heard: "Or Link", term: "Auralink")],
        [TermReplacement(heard: "aura link", term: "Auralink")],
        [],
      ])
    // A transcrição bruta fica como o motor ouviu.
    let raw = try JSONDecoder().decode(
      RawTranscript.self,
      from: Data(contentsOf: bench.sessionFolder.appending(path: "transcricao-bruta.json")))
    #expect(raw.microphone == heard)
  }

  @Test("valem as grafias de quando a gravação começou")
  func frozenAtTheStart() async throws {
    let live = ChangingTerms(list)
    let bench = try Bench(transcriber: ScriptedTranscriber(segments: heard))
    defer { bench.cleanUp() }
    bench.instructions = { live.instructions }
    let session = bench.makeSession()

    await session.start()
    live.set("Orbitrack (ouvido como Or Link)")
    bench.clock.advance(65)
    await session.stop()

    #expect(try bench.exportedText().contains("Hoje a pauta é o Auralink."))
  }

  @Test("a recuperação usa as grafias congeladas no manifesto")
  func recoveryUsesTheFrozenList() async throws {
    let bench = try bench()
    defer { bench.cleanUp() }
    let crashed = bench.makeSession()
    await crashed.start()
    bench.clock.advance(65)
    await bench.waitForMicrophone(seconds: 65)
    let fresh = try Bench.reopening(bench)
    defer { fresh.cleanUp() }
    let session = fresh.makeSession()
    session.resumePendingSessions()

    await session.recover(fixedID)

    #expect(try fresh.exportedText().contains("Hoje a pauta é o Auralink."))
    await crashed.stop()
  }

  @Test("sem grafias na lista, o documento sai sem o campo das trocas")
  func untouchedWithoutAliases() async throws {
    let bench = try bench(terms: "Auralink\nQuixaba")
    defer { bench.cleanUp() }
    let session = bench.makeSession()

    await record(session, on: bench)

    #expect(try bench.exportedText().contains("Hoje a pauta é o Or Link."))
    let json = try String(
      contentsOf: bench.sessionFolder.appending(path: "documento.json"), encoding: .utf8)
    #expect(!json.contains("replacements"))
  }
}
