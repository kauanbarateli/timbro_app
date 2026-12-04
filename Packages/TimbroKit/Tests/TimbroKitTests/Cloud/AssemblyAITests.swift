import AVFoundation
import Foundation
import Testing

@testable import TimbroKit

private func audioFile() throws -> URL {
  let url = FileManager.default.temporaryDirectory.appending(
    path: "timbro-nuvem-\(UUID().uuidString).m4a")
  try Data("áudio de mentira".utf8).write(to: url)
  return url
}

private func failure(of operation: () async throws -> Void) async -> CloudError? {
  do {
    try await operation()
    return nil
  } catch {
    return error as? CloudError
  }
}

@Suite("AssemblyAI")
struct AssemblyAITests {
  @Test("a UE é a região padrão, e os EUA, a outra")
  func regions() {
    #expect(CloudSettings().region == .eu)
    #expect(AssemblyAI.baseURL(for: .eu).absoluteString == "https://api.eu.assemblyai.com")
    #expect(AssemblyAI.baseURL(for: .us).absoluteString == "https://api.assemblyai.com")
  }

  @Test("envia o áudio com a chave no cabeçalho, sem Bearer, e devolve a referência")
  func upload() async throws {
    let server = FakeAssemblyAI()
    let file = try audioFile()
    defer { try? FileManager.default.removeItem(at: file) }

    let reference = try await server.client(key: "chave-secreta").upload(file)

    #expect(reference.hasPrefix("https://cdn.assemblyai.test/upload/"))
    let sent = try #require(server.requests.first)
    #expect(sent.method == "POST")
    #expect(sent.path == "/v2/upload")
    #expect(sent.headers["authorization"] == "chave-secreta")
    #expect(sent.headers["content-type"] == "application/octet-stream")
    #expect(server.uploads == [Data("áudio de mentira".utf8)])
  }

  @Test("o pedido leva o áudio, o modelo, o idioma, as vozes e os termos aceitos")
  func submit() async throws {
    let server = FakeAssemblyAI()
    let terms = [
      "Timbro", "Marina Prado", "uma frase de sete palavras é longa demais", "Projeto Xisto",
    ]

    let id = try await server.client().submit(
      "https://cdn.assemblyai.test/upload/1",
      job: CloudJob(language: "pt-BR", separatesVoices: true, terms: terms))

    #expect(id.hasPrefix("pedido-"))
    let body = try #require(server.submits.first).json
    #expect(body["audio_url"] as? String == "https://cdn.assemblyai.test/upload/1")
    #expect(body["speech_models"] as? [String] == ["universal-2"])
    #expect(body["language_code"] as? String == "pt")
    #expect(body["speaker_labels"] as? Bool == true)
    #expect(body["punctuate"] as? Bool == true)
    #expect(body["format_text"] as? Bool == true)
    #expect(body["keyterms_prompt"] as? [String] == ["Timbro", "Marina Prado", "Projeto Xisto"])
    #expect(Set(body.keys).count == 7)
  }

  @Test("sem termos o campo não vai, e o modelo congelado vai")
  func submitWithoutTerms() async throws {
    let server = FakeAssemblyAI()
    var settings = CloudSettings()
    settings.model = "assemblyai-stt-3-7"

    _ = try await server.client(settings: settings).submit(
      "https://cdn.assemblyai.test/upload/1",
      job: CloudJob(language: "en-US", separatesVoices: false, terms: []))

    let body = try #require(server.submits.first).json
    #expect(body["keyterms_prompt"] == nil)
    #expect(body["speaker_labels"] as? Bool == false)
    #expect(body["language_code"] as? String == "en_us")
    #expect(body["speech_models"] as? [String] == ["assemblyai-stt-3-7"])
  }

  @Test(
    "o idioma das Instruções vira o código do serviço",
    arguments: [
      ("pt-BR", "pt"), ("pt_PT", "pt"), ("en-US", "en_us"), ("en-GB", "en_uk"), ("en", "en"),
      ("es-ES", "es"), ("fr-FR", "fr"), ("zh-Hans-CN", "zh"),
    ])
  func languageCodes(identifier: String, code: String) {
    #expect(AssemblyAI.languageCode(identifier) == code)
  }

  @Test("na faixa com vozes, cada fala vira um turno e as palavras, trechos, em segundos")
  func completedWithSpeakers() async throws {
    let server = FakeAssemblyAI(pendingPolls: 0)
    let client = server.client()
    let id = try await client.submit(
      "https://cdn.assemblyai.test/upload/1",
      job: CloudJob(language: "pt-BR", separatesVoices: true, terms: []))

    let status = try await client.status(of: id)

    guard case .completed(let transcript) = status else {
      Issue.record("esperava o resultado, veio \(status)")
      return
    }
    #expect(transcript.turns.map(\.group) == ["B", "A", "B"])
    #expect(transcript.turns.map(\.start) == [6.1, 16, 30.2])
    #expect(
      transcript.segments.map(\.text) == [
        "Nuvem: bom dia, estamos ouvindo.", "Nuvem: vou revisar o orçamento até sexta.",
        "Nuvem: fechado, então.",
      ])
    #expect(transcript.segments[0].start == 6.1)
    #expect(!transcript.segments[0].words.isEmpty)
  }

  @Test("na faixa do microfone, as palavras viram trechos, sem turnos")
  func completedWithoutSpeakers() async throws {
    let server = FakeAssemblyAI(pendingPolls: 0)
    let client = server.client()
    let id = try await client.submit(
      "https://cdn.assemblyai.test/upload/1",
      job: CloudJob(language: "pt-BR", separatesVoices: false, terms: []))

    guard case .completed(let transcript) = try await client.status(of: id) else {
      Issue.record("esperava o resultado")
      return
    }

    #expect(transcript.turns.isEmpty)
    #expect(
      transcript.segments.map(\.text) == [
        "Nuvem: bom dia, vamos começar.", "Nuvem: obrigado a todos!",
      ])
    #expect(transcript.segments[1].start == 41.7)
  }

  @Test("as falas valem mesmo quando a resposta não repete speaker_labels")
  func utterancesWithoutTheFlag() throws {
    let heard = try AssemblyAI.transcript(
      from: .init(
        status: "completed", text: "oi",
        utterances: [.init(speaker: "A", start: 0, end: 1_000, text: "oi")]))

    #expect(heard.turns.map(\.group) == ["A"])
    #expect(heard.segments.map(\.text) == ["oi"])
  }

  @Test("uma faixa sem fala vem vazia, e não é erro")
  func emptyTranscript() throws {
    let silent = try AssemblyAI.transcript(
      from: .init(status: "completed", text: "", speakerLabels: true))
    #expect(silent == CloudTranscript())
    let muted = try AssemblyAI.transcript(from: .init(status: "completed", speakerLabels: false))
    #expect(muted == CloudTranscript())
  }

  @Test("texto sem palavras, falas sem falante ou tempos tortos são resposta ruim")
  func malformedTranscripts() {
    let word = AssemblyAI.TranscriptReply.Word(text: "oi", start: 10, end: 5)
    let replies: [AssemblyAI.TranscriptReply] = [
      .init(status: "completed", text: "oi", speakerLabels: false),
      .init(status: "completed", text: "oi", speakerLabels: true),
      .init(status: "completed", text: "oi", speakerLabels: false, words: [word]),
      .init(
        status: "completed", text: "oi", speakerLabels: true,
        utterances: [.init(start: 0, end: 10, text: "oi")]),
    ]
    for reply in replies {
      #expect(throws: CloudError.badResponse) { try AssemblyAI.transcript(from: reply) }
    }
  }

  @Test("o estado de erro vira falha, e o de saldo diz que é saldo")
  func errorStatus() async throws {
    let server = FakeAssemblyAI(.failedToTranscribe)
    let client = server.client()
    server.mode = .ok
    let id = try await client.submit(
      "https://cdn.assemblyai.test/upload/1",
      job: CloudJob(language: "pt-BR", separatesVoices: false, terms: []))
    server.mode = .failedToTranscribe

    #expect(await failure(of: { _ = try await client.status(of: id) }) == .failedToTranscribe)
    #expect(
      AssemblyAI.failure(
        status: 400,
        body: Data(#"{"error":"Your current account balance is negative. Please top up"}"#.utf8))
        == .insufficientFunds)
  }

  @Test(
    "cada status que não é 200 vira um motivo",
    arguments: [
      (400, CloudError.refused), (401, .unauthorized), (403, .forbidden), (404, .notFound),
      (422, .refused), (429, .rateLimited), (500, .unavailable), (503, .unavailable),
      (302, .badResponse),
    ])
  func statusCodes(status: Int, expected: CloudError) {
    #expect(AssemblyAI.failure(status: status, body: Data()) == expected)
  }

  @Test("recusada a chave, o limite e a falta de rede saem como motivo")
  func failures() async throws {
    let file = try audioFile()
    defer { try? FileManager.default.removeItem(at: file) }
    for (mode, expected) in [
      (FakeAssemblyAI.Mode.unauthorized, CloudError.unauthorized), (.limit, .rateLimited),
      (.offline, .offline),
    ] {
      let server = FakeAssemblyAI(mode)
      #expect(await failure(of: { _ = try await server.client().upload(file) }) == expected)
    }
  }

  @Test("o limite é tentado de novo; a chave recusada, não")
  func retries() async throws {
    let file = try audioFile()
    defer { try? FileManager.default.removeItem(at: file) }
    let limited = FakeAssemblyAI(.limit)
    _ = await failure(of: { _ = try await limited.client().upload(file) })
    #expect(limited.requests.count == 3)

    let refused = FakeAssemblyAI(.unauthorized)
    _ = await failure(of: { _ = try await refused.client().upload(file) })
    #expect(refused.requests.count == 1)
  }

  @Test("a consulta não se repete sozinha: quem decide é quem espera")
  func statusDoesNotRetry() async {
    let server = FakeAssemblyAI(.limit)

    #expect(await failure(of: { _ = try await server.client().status(of: "abc") }) == .rateLimited)
    #expect(server.requests.count == 1)
  }

  @Test("testar a chave lista um pedido, sem enviar áudio")
  func checkAccess() async throws {
    let server = FakeAssemblyAI()

    try await server.client().checkAccess()

    let sent = try #require(server.requests.first)
    #expect(sent.method == "GET")
    #expect(sent.path == "/v2/transcript")
    #expect(sent.url.query() == "limit=1")
    #expect(sent.body.isEmpty)
    #expect(server.uploads.isEmpty)

    server.mode = .unauthorized
    #expect(await failure(of: { try await server.client().checkAccess() }) == .unauthorized)
  }

  @Test("apagar o que já não existe vale como apagado")
  func deleteMissing() async throws {
    let server = FakeAssemblyAI()

    try await server.client().delete("nunca-existiu")

    #expect(server.requests.map(\.method) == ["DELETE"])
  }

  @Test("um identificador com caminho não vira endereço")
  func identifiers() async throws {
    let server = FakeAssemblyAI()

    #expect(
      await failure(of: { _ = try await server.client().status(of: "../upload") }) == .notFound)
    try await server.client().delete("a/b")

    #expect(server.requests.isEmpty)
  }

  @Test("a chave não se deixa imprimir")
  func keyStaysSecret() {
    let client = AssemblyAI(key: "chave-que-nao-aparece")
    var dumped = ""
    dump(client, to: &dumped)

    for text in ["\(client)", String(describing: client), String(reflecting: client), dumped] {
      #expect(!text.contains("chave-que-nao-aparece"))
    }
  }

  @Test("a chave sai do cofre na hora, e sem ela a falha diz que falta")
  func resolve() throws {
    #expect(throws: CloudError.missingKey) {
      try AssemblyAI.resolve(CloudSettings(), vault: MemoryAPIKeyVault())
    }
    let client = try AssemblyAI.resolve(
      CloudSettings(region: .us), vault: MemoryAPIKeyVault("chave"))
    #expect(client.region == .us)
  }
}

@Suite("Nuvem · áudio do envio")
struct CloudAudioTests {
  @Test("a faixa vira AAC mono, com a mesma duração e uma fração do tamanho")
  func compresses() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "timbro-aac-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let track = folder.appending(path: "remota.caf")
    let writer = try TrackWriter(url: track)
    let rate = TrackFormat.sampleRate
    let samples = (0..<Int(rate * 60)).map { index -> Float in
      let time = Double(index) / rate
      return Float(0.3 * sin(2 * .pi * 220 * time) * max(0, sin(2 * .pi * 0.7 * time)))
    }
    let buffer = try #require(
      AVAudioPCMBuffer(
        pcmFormat: TrackFormat.processing, frameCapacity: AVAudioFrameCount(samples.count)))
    samples.withUnsafeBufferPointer { values in
      buffer.floatChannelData![0].update(from: values.baseAddress!, count: values.count)
    }
    buffer.frameLength = AVAudioFrameCount(samples.count)
    try writer.append(buffer)
    _ = writer.finish()

    let sent = folder.appending(path: CloudAudio.fileName(for: .remote))
    try await CloudAudio.compress(track, to: sent)

    let audio = try AVAudioFile(forReading: sent)
    #expect(audio.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatMPEG4AAC)
    #expect(audio.fileFormat.channelCount == 1)
    #expect(abs(Double(audio.length) / audio.processingFormat.sampleRate - 60) < 0.2)
    let original = try #require(track.resourceValues(forKeys: [.fileSizeKey]).fileSize)
    let compact = try #require(sent.resourceValues(forKeys: [.fileSizeKey]).fileSize)
    #expect(compact < original / 7)
  }
}
