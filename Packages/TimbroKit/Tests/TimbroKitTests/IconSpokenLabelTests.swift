import Foundation
import Testing

@testable import TimbroKit

@Suite("Ícone flutuante: o que o VoiceOver lê")
struct IconSpokenLabelTests {
  @Test("gravando, o ícone diz o estado e há quanto tempo: 'Timbro, gravando, 12 minutos'")
  func recordingSaysHowLong() {
    #expect(
      IconPose.recording.accessibilityLabel(elapsed: 12 * 60 + 48) == "Timbro, gravando, 12 minutos"
    )
    #expect(
      IconPose.recording.accessibilityLabel(elapsed: 20) == "Timbro, gravando, menos de 1 minuto")
    #expect(
      IconPose.paused.accessibilityLabel(elapsed: 3900)
        == "Timbro, gravação pausada, 1 hora e 5 minutos")
  }

  @Test("fora da gravação, o tempo não entra na frase")
  func otherPosesIgnoreTheClock() {
    for pose in [IconPose.idle, .processing, .writing, .done, .failed] {
      #expect(pose.accessibilityLabel(elapsed: 900) == pose.accessibilityLabel)
    }
  }

  @Test("sem tempo conhecido, vale a frase do estado")
  func withoutAClockUsesTheStateOnly() {
    #expect(IconPose.recording.accessibilityLabel(elapsed: nil) == "Timbro, gravando")
  }

  @Test("cada pose se lê de um jeito diferente")
  func everyPoseReadsDifferently() {
    let poses: [IconPose] = [.idle, .recording, .paused, .processing, .writing, .done, .failed]
    #expect(Set(poses.map(\.accessibilityLabel)).count == poses.count)
  }
}
