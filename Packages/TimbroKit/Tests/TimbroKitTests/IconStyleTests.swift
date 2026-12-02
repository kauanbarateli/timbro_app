import Foundation
import Testing

@testable import TimbroKit

@MainActor
@Suite("Ícone flutuante: formato escolhido")
struct IconStyleTests {
  private let store = TestDefaults()

  @Test("são cinco formatos: três clássicos e dois animados, nas ordens das pranchas 04 e 05")
  func theFiveStyles() {
    #expect(IconStyle.allCases == [.round, .pill, .square, .orb, .timbro])
    #expect(IconStyle.classics.map(\.title) == ["Redondo", "Pílula", "Quadrado"])
    #expect(IconStyle.animated.map(\.title) == ["Orbe", "Timbro"])
    #expect(IconStyle.allCases.filter(\.isAnimated) == [.orb, .timbro])
  }

  @Test("sem nada guardado vale o Redondo, o formato de antes")
  func defaultsToRound() {
    defer { store.cleanUp() }
    #expect(Preferences(defaults: store.defaults).iconStyle == .round)
    #expect(SettingsModel(preferences: Preferences(defaults: store.defaults)).iconStyle == .round)
  }

  @Test("o formato aplicado persiste, e um nome que o app não conhece volta ao Redondo")
  func persistsAndIgnoresUnknownNames() {
    defer { store.cleanUp() }
    let preferences = Preferences(defaults: store.defaults)
    preferences.iconStyle = .orb
    #expect(Preferences(defaults: store.defaults).iconStyle == .orb)

    store.defaults.set("hexagono", forKey: "appearance.iconStyle")
    #expect(preferences.iconStyle == .round)
  }

  @Test("marcar um cartão só muda a prévia; Usar este formato guarda e avisa o ícone")
  func previewDoesNotApplyUntilConfirmed() {
    defer { store.cleanUp() }
    let settings = SettingsModel(preferences: Preferences(defaults: store.defaults))
    var applied: [IconStyle] = []
    settings.onIconStyleApplied = { applied.append($0) }

    settings.previewStyle = .timbro
    #expect(settings.iconStyle == .round)
    #expect(settings.canApplyPreviewStyle)
    #expect(Preferences(defaults: store.defaults).iconStyle == .round)
    #expect(applied.isEmpty)

    settings.applyPreviewStyle()
    #expect(settings.iconStyle == .timbro)
    #expect(!settings.canApplyPreviewStyle)
    #expect(Preferences(defaults: store.defaults).iconStyle == .timbro)
    #expect(applied == [.timbro])

    // Aplicar o que já vale não avisa de novo.
    settings.applyPreviewStyle()
    #expect(applied == [.timbro])
  }

  @Test("um modelo novo abre com o formato aplicado marcado")
  func reopenedModelStartsOnTheAppliedStyle() {
    defer { store.cleanUp() }
    let first = SettingsModel(preferences: Preferences(defaults: store.defaults))
    first.previewStyle = .pill
    first.applyPreviewStyle()

    let reopened = SettingsModel(preferences: Preferences(defaults: store.defaults))
    #expect(reopened.iconStyle == .pill)
    #expect(reopened.previewStyle == .pill)
  }
}

@Suite("Ícone flutuante: pose por estado da sessão")
struct IconPoseTests {
  private let file = URL(filePath: "/tmp/Reunião.md")

  @Test("cada estado da sessão tem a sua pose")
  func poseForEachState() {
    #expect(IconPose(state: .ready) == .idle)
    #expect(IconPose(state: .reviewing) == .idle)
    #expect(IconPose(state: .recording(startedAt: .now)) == .recording)
    #expect(IconPose(state: .paused(elapsed: 12)) == .paused)
    #expect(IconPose(state: .processing(step: .transcribing, progress: 0.2)) == .processing)
    #expect(IconPose(state: .processing(step: .separatingVoices, progress: 0.5)) == .processing)
    #expect(IconPose(state: .processing(step: .writingMarkdown, progress: 0.9)) == .writing)
    #expect(IconPose(state: .saved(file: file, version: 1, needsReview: false)) == .done)
  }

  @Test("falha, permissão, gravação interrompida e pasta indisponível pedem atenção")
  func attentionStates() {
    #expect(IconPose(state: .failed(reason: .capture("x"), recoverable: true)) == .failed)
    #expect(IconPose(state: .needsPermission(missing: [.microphone])) == .failed)
    #expect(IconPose(state: .interrupted(sessionID: UUID())) == .failed)
    #expect(
      IconPose(state: .exportPending(reason: .folderUnavailable(path: "/Volumes/Externo")))
        == .failed)
  }

  @Test("só gravando o ícone reage ao áudio")
  func onlyRecordingReactsToAudio() {
    let poses: [IconPose] = [.idle, .recording, .paused, .processing, .writing, .done, .failed]
    #expect(poses.filter(\.reactsToAudio) == [.recording])
  }

  @Test("o VoiceOver diz o estado depois de Timbro")
  func spokenLabels() {
    #expect(IconPose.recording.accessibilityLabel == "Timbro, gravando")
    #expect(IconPose.idle.accessibilityLabel == "Timbro, pronto para gravar")
    #expect(IconPose.failed.accessibilityLabel == "Timbro, precisa de atenção")
  }
}

@Suite("Ícone flutuante: forma que recebe o clique")
struct IconStyleGeometryTests {
  @Test("o Redondo e o Orbe respondem num círculo de 46 pt, e a Pílula é mais larga que alta")
  func sizesFromTheBoards() {
    #expect(IconStyle.round.bodySize == CGSize(width: 46, height: 46))
    #expect(IconStyle.orb.bodySize == IconStyle.round.bodySize)
    #expect(IconStyle.pill.bodySize.width > IconStyle.pill.bodySize.height)
  }

  @Test("o círculo responde no centro e na borda, e deixa passar o canto do quadrado em volta")
  func circleHitTest() {
    #expect(IconStyle.round.contains(.zero))
    #expect(IconStyle.round.contains(CGPoint(x: 22, y: 0)))
    #expect(!IconStyle.round.contains(CGPoint(x: 23.5, y: 0)))
    // O canto do quadrado de 46 pt fica fora do círculo.
    #expect(!IconStyle.round.contains(CGPoint(x: 20, y: 20)))
    #expect(!IconStyle.orb.contains(CGPoint(x: 20, y: 20)))
  }

  @Test("o Quadrado tem cantos suaves: o canto exato fica de fora, e o meio do lado responde")
  func squareHitTest() {
    #expect(IconStyle.square.contains(CGPoint(x: 22.9, y: 0)))
    #expect(IconStyle.square.contains(CGPoint(x: 18, y: 18)))  // dentro do arco de 13 pt
    #expect(!IconStyle.square.contains(CGPoint(x: 22.9, y: 22.9)))
    #expect(!IconStyle.square.contains(CGPoint(x: 24, y: 0)))
  }

  @Test("a Pílula tem as pontas redondas e o meio reto")
  func pillHitTest() {
    #expect(IconStyle.pill.contains(CGPoint(x: 38, y: 0)))
    #expect(IconStyle.pill.contains(CGPoint(x: 10, y: 20)))
    #expect(!IconStyle.pill.contains(CGPoint(x: 38, y: 18)))  // fora da ponta redonda
    #expect(!IconStyle.pill.contains(CGPoint(x: 0, y: 22)))
    #expect(!IconStyle.pill.contains(CGPoint(x: 40, y: 0)))
  }
}
