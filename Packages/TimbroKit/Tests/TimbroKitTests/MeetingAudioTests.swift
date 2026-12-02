import CoreAudio
import Foundation
import Testing

@testable import TimbroKit

@Suite("Origem do áudio da reunião")
struct MeetingAudioSourceTests {
  @Test("o escopo de um navegador avisa que as outras abas com som entram")
  func browserScope() {
    let scope = CaptureScope(app: firefox)
    #expect(scope.sharesAudioAcrossTabs)
    #expect(scope.summary == "Todo o áudio do Firefox: outras abas com som entram na gravação")
  }

  @Test("o escopo de um app de chamada é só o áudio do app")
  func appScope() {
    let scope = CaptureScope(app: whatsApp)
    #expect(!scope.sharesAudioAcrossTabs)
    #expect(scope.summary == "Todo o áudio do WhatsApp")
  }

  @Test(
    "os navegadores conhecidos compartilham o áudio entre abas",
    arguments: [
      "org.mozilla.firefox", "com.apple.Safari", "com.google.Chrome", "com.microsoft.edgemac",
      "com.brave.Browser", "company.thebrowser.Browser",
    ])
  func knownBrowsers(bundleID: String) {
    #expect(
      CaptureScope(app: SourceApp(bundleID: bundleID, name: "Navegador")).sharesAudioAcrossTabs)
  }

  @Test("cada método de captura pede a sua permissão")
  func permissionPerMethod() {
    #expect(CaptureMethod.tapApp.permission == .systemAudio)
    #expect(CaptureMethod.screenCaptureKit.permission == .screenRecording)
  }

  @Test("o aviso de faixa muda cita o app")
  func silentWarningText() {
    let warning = SourceWarning.meetingAudioSilent(appName: "WhatsApp")
    #expect(warning.message == "Sem áudio do WhatsApp")
    #expect(warning.explanation.contains("WhatsApp"))
  }
}

@Suite("Apps com áudio no Mac")
struct AudioAppCatalogTests {
  private func process(
    _ path: String, bundleID: String = "", output: Bool = false, pid: Int32 = 100
  ) -> AudioProcessInfo {
    AudioProcessInfo(pid: pid, bundleID: bundleID, executablePath: path, isOutputOpen: output)
  }

  /// Um catálogo de apps instalados para a resolução do caminho.
  private let installed: [String: SourceApp] = [
    "/Applications/Firefox.app": firefox,
    "/Applications/WhatsApp.app": whatsApp,
    "/Applications/Timbro.app": SourceApp(bundleID: "com.kauanbarateli.timbro", name: "Timbro"),
    "/System/Applications/Music.app": SourceApp(bundleID: "com.apple.Music", name: "Música"),
    "/Applications/zoom.us.app": SourceApp(bundleID: "us.zoom.xos", name: "Zoom"),
  ]

  private func group(
    _ processes: [AudioProcessInfo], excluding: Set<String> = ["com.kauanbarateli.timbro"]
  ) -> [AudioAppListing] {
    AudioAppCatalog.group(processes, excluding: excluding) { installed[$0] }
  }

  @Test("os processos de um app, até os auxiliares, viram uma linha só")
  func helpersMergeIntoTheirApp() {
    let listing = group([
      process("/Applications/Firefox.app/Contents/MacOS/firefox", bundleID: "org.mozilla.firefox"),
      process(
        "/Applications/Firefox.app/Contents/MacOS/plugin-container.app/Contents/MacOS/plugin-container",
        bundleID: "org.mozilla.plugincontainer", output: true, pid: 101),
    ])
    #expect(listing.map(\.app) == [firefox])
    #expect(listing[0].isOutputOpen)
  }

  @Test("o auxiliar fica dentro do .app mais externo, e é esse que dá o nome")
  func nestedHelperUsesOutermostApp() {
    let listing = group([
      process(
        "/Applications/WhatsApp.app/Contents/Frameworks/WhatsApp Helper.app/Contents/MacOS/WhatsApp Helper",
        bundleID: "net.whatsapp.WhatsApp.helper")
    ])
    #expect(listing.map(\.app) == [whatsApp])
  }

  @Test("daemons do sistema e o próprio Timbro ficam fora da lista")
  func systemProcessesAndSelfAreHidden() {
    let listing = group([
      process("/usr/sbin/coreaudiod", bundleID: "com.apple.audio.coreaudiod"),
      process("", bundleID: "com.example.unknown"),
      process(
        "/Applications/Timbro.app/Contents/MacOS/Timbro", bundleID: "com.kauanbarateli.timbro"),
      process(
        "/Applications/WhatsApp.app/Contents/MacOS/WhatsApp", bundleID: "net.whatsapp.WhatsApp"),
    ])
    #expect(listing.map(\.app) == [whatsApp])
  }

  @Test("um app que o macOS não sabe resolver não entra")
  func unresolvedAppIsSkipped() {
    let listing = group([process("/Applications/Fantasma.app/Contents/MacOS/Fantasma")])
    #expect(listing.isEmpty)
  }

  @Test("com saída aberta primeiro, depois por nome")
  func ordering() {
    let listing = group([
      process("/System/Applications/Music.app/Contents/MacOS/Music", pid: 1),
      process("/Applications/zoom.us.app/Contents/MacOS/zoom.us", output: true, pid: 2),
      process("/Applications/Firefox.app/Contents/MacOS/firefox", output: true, pid: 3),
    ])
    #expect(listing.map(\.app.name) == ["Firefox", "Zoom", "Música"])
  }

  @Test("o .app mais externo do executável")
  func outermostAppPath() {
    #expect(
      AudioAppCatalog.outermostAppPath(of: "/Applications/Firefox.app/Contents/MacOS/firefox")
        == "/Applications/Firefox.app")
    #expect(AudioAppCatalog.outermostAppPath(of: "/usr/sbin/coreaudiod") == nil)
    #expect(AudioAppCatalog.outermostAppPath(of: "") == nil)
  }
}

@Suite("Mistura de canais")
struct MonoMixTests {
  /// Roda o `monoMix` sobre buffers de Float32 montados à mão.
  private func mix(_ buffers: [(channels: UInt32, samples: [Float])]) -> [Float] {
    // O mínimo de um buffer; `count` diz quantos valem.
    var list = AudioBufferList.allocate(maximumBuffers: max(1, buffers.count))
    list.count = buffers.count
    var storage: [UnsafeMutablePointer<Float>] = []
    defer {
      for pointer in storage { pointer.deallocate() }
    }
    for (index, buffer) in buffers.enumerated() {
      let pointer = UnsafeMutablePointer<Float>.allocate(capacity: buffer.samples.count)
      pointer.initialize(from: buffer.samples, count: buffer.samples.count)
      storage.append(pointer)
      list[index] = AudioBuffer(
        mNumberChannels: buffer.channels,
        mDataByteSize: UInt32(buffer.samples.count * MemoryLayout<Float>.size), mData: pointer)
    }
    defer { free(list.unsafeMutablePointer) }
    return monoMix(list)
  }

  @Test("estéreo intercalado vira a média dos canais")
  func interleavedStereo() {
    #expect(mix([(2, [1, 0, 1, 0, 0.5, 0.5])]) == [0.5, 0.5, 0.5])
  }

  @Test("canais em buffers separados viram a média dos canais")
  func planarStereo() {
    #expect(mix([(1, [1, 1, 1]), (1, [0, 0, 0])]) == [0.5, 0.5, 0.5])
  }

  @Test("mono passa sem mudar")
  func mono() {
    #expect(mix([(1, [0.25, -0.25])]) == [0.25, -0.25])
  }

  @Test("lista vazia dá nenhuma amostra")
  func empty() {
    #expect(mix([]) == [])
  }
}

@Suite("Documento: microfone e faixa remota")
struct DocumentBuilderTests {
  private func build(
    microphone: [Segment], remote: [Segment]?, microphoneGaps: [TrackGap] = [],
    remoteGaps: [TrackGap] = [], userName: String? = nil
  ) -> SessionDocument {
    DocumentBuilder.build(
      sessionID: fixedID, title: "Reunião", startedAt: Date(timeIntervalSince1970: 0), duration: 60,
      sourceLabel: "Firefox", microphone: microphone, remote: remote,
      microphoneGaps: microphoneGaps,
      remoteGaps: remoteGaps, userName: userName)
  }

  @Test("as falas das duas faixas saem ordenadas pelo início")
  func utterancesAreInterleaved() {
    let document = build(
      microphone: [Segment(start: 2, end: 3, text: "a"), Segment(start: 10, end: 11, text: "c")],
      remote: [Segment(start: 6, end: 7, text: "b")])
    #expect(document.utterances.map(\.text) == ["a", "b", "c"])
    #expect(document.utterances.map(\.speakerID.rawValue) == ["voce", "participante-1", "voce"])
  }

  @Test("falas que começam juntas mantêm a ordem: microfone primeiro")
  func tiesKeepMicrophoneFirst() {
    let document = build(
      microphone: [Segment(start: 5, end: 6, text: "eu")],
      remote: [Segment(start: 5, end: 6, text: "outra pessoa")])
    #expect(document.utterances.map(\.text) == ["eu", "outra pessoa"])
  }

  @Test("o Participante 1 só existe quando a faixa remota tem fala")
  func participantOnlyWithSpeech() {
    let silent = build(microphone: [], remote: [Segment(start: 1, end: 2, text: "   ")])
    #expect(silent.speakers.map(\.displayName) == ["Você"])
    let noTrack = build(microphone: [], remote: nil)
    #expect(noTrack.speakers.map(\.displayName) == ["Você"])
    let spoken = build(microphone: [], remote: [Segment(start: 1, end: 2, text: "oi")])
    #expect(spoken.speakers.map(\.displayName) == ["Você", "Participante 1"])
    #expect(spoken.speakers[1].kind == .voiceGroup(1))
  }

  @Test("o nome configurado vale para o microfone, e a outra pessoa continua Participante 1")
  func configuredNameDoesNotTouchParticipant() {
    let document = build(
      microphone: [], remote: [Segment(start: 1, end: 2, text: "oi")], userName: "Kauan")
    #expect(document.speakers.map(\.displayName) == ["Kauan", "Participante 1"])
  }

  @Test("só lacunas de 2 s ou mais entram no texto, cada uma com o seu motivo")
  func gapsAreReportedFromTwoSeconds() {
    let document = build(
      microphone: [], remote: [],
      microphoneGaps: [
        TrackGap(kind: .interruption, start: 30, duration: 2),
        TrackGap(kind: .interruption, start: 40, duration: 1.99),
      ],
      remoteGaps: [
        TrackGap(kind: .startup, start: 0, duration: 0.3),
        TrackGap(kind: .interruption, start: 10, duration: 5),
      ])
    #expect(
      document.gaps == [
        Gap(start: 10, end: 15, reason: .meetingAudioUnavailable),
        Gap(start: 30, end: 32, reason: .microphoneUnavailable),
      ])
  }
}

@Suite("Subtítulo do painel Gravando")
struct RecordingSourcesSummaryTests {
  @Test("só o microfone: Microfone ativo")
  func microphoneOnly() {
    let summary = RecordingSourcesSummary(sourceApp: nil)
    #expect(summary.subtitle == "Microfone ativo")
    #expect(summary.alert == nil)
    #expect(summary.help == nil)
  }

  @Test("as duas fontes: Microfone e áudio da reunião ativos, e a dica traz o escopo real")
  func bothSources() {
    let summary = RecordingSourcesSummary(sourceApp: firefox)
    #expect(summary.subtitle == "Microfone e áudio da reunião ativos")
    #expect(summary.alert == nil)
    #expect(summary.help == "Todo o áudio do Firefox: outras abas com som entram na gravação")
  }

  @Test("reunião muda: não afirma que o áudio da reunião está ativo, e avisa")
  func silentMeeting() {
    let summary = RecordingSourcesSummary(
      sourceApp: whatsApp, warning: .meetingAudioSilent(appName: "WhatsApp"))
    #expect(summary.subtitle == "Microfone ativo")
    #expect(summary.alert == "Sem áudio do WhatsApp")
    #expect(summary.help?.contains("permissão de áudio do sistema") == true)
  }
}
