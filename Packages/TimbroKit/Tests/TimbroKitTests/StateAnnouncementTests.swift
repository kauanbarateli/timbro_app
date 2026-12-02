import Foundation
import Testing

@testable import TimbroKit

@Suite("Anúncio de cada estado para o VoiceOver")
struct StateAnnouncementTests {
  private let file = URL(fileURLWithPath: "/tmp/Reunião.md")

  /// Um representante de cada estado da seção 5 da especificação.
  private var everyState: [SessionState] {
    [
      .ready,
      .needsPermission(missing: [.microphone]),
      .recording(startedAt: Date(timeIntervalSince1970: 0)),
      .paused(elapsed: 768),
      .processing(step: .transcribing, progress: 0.3),
      .processing(step: .separatingVoices, progress: 0),
      .processing(step: .writingMarkdown, progress: 0.5),
      .saved(file: file, version: 1, needsReview: false),
      .exportPending(reason: .folderUnavailable(path: "/tmp/x")),
      .reviewing,
      .failed(reason: .capture("x"), recoverable: false),
      .interrupted(sessionID: UUID()),
    ]
  }

  @Test("toda transição de estado gera um anúncio que começa por Timbro")
  func everyStateHasAnAnnouncement() {
    for state in everyState {
      let announcement = StateAnnouncement(state: state)
      #expect(announcement != nil, "\(state.kind)")
      #expect(announcement?.text.hasPrefix("Timbro") == true, "\(state.kind)")
    }
  }

  @Test("os estados que o ícone mostra do mesmo jeito (atenção) se anunciam de jeitos diferentes")
  func attentionStatesAreDistinct() {
    let attention: [SessionState] = [
      .needsPermission(missing: [.microphone]),
      .exportPending(reason: .folderUnavailable(path: "/tmp/x")),
      .failed(reason: .capture("x"), recoverable: true),
      .interrupted(sessionID: UUID()),
    ]
    let texts = attention.compactMap { StateAnnouncement(state: $0)?.text }
    #expect(Set(texts).count == attention.count)
    #expect(attention.allSatisfy { StateAnnouncement(state: $0)?.priority == .high })
  }

  @Test("as palavras de cada estado")
  func wording() {
    func text(_ state: SessionState, pause: PauseReason? = nil) -> String? {
      StateAnnouncement(state: state, pauseReason: pause)?.text
    }
    #expect(text(.ready) == "Timbro, pronto para gravar")
    #expect(text(.recording(startedAt: .now)) == "Timbro, gravando")
    #expect(text(.paused(elapsed: 5)) == "Timbro, gravação pausada")
    #expect(
      text(.paused(elapsed: 5), pause: .systemSleep)
        == "Timbro, gravação pausada porque o Mac entrou em repouso")
    #expect(
      text(.processing(step: .transcribing, progress: 0)) == "Timbro, transcrevendo a gravação")
    #expect(text(.processing(step: .separatingVoices, progress: 0)) == "Timbro, separando as vozes")
    #expect(
      text(.processing(step: .writingMarkdown, progress: 0)) == "Timbro, gerando o Markdown")
    #expect(text(.saved(file: file, version: 1, needsReview: false)) == "Timbro, transcrição salva")
    #expect(
      text(.saved(file: file, version: 1, needsReview: true))
        == "Timbro, transcrição salva. Há falantes para revisar.")
    #expect(text(.reviewing) == "Timbro, revisão de falantes aberta")
  }

  @Test("a permissão que falta aparece no anúncio")
  func permissionNamesWhatIsMissing() {
    func text(_ missing: Set<Permission>) -> String {
      StateAnnouncement(state: .needsPermission(missing: missing))?.text ?? ""
    }
    #expect(text([.microphone]) == "Timbro precisa de permissão: microfone")
    #expect(text([.systemAudio]) == "Timbro precisa de permissão: áudio da reunião")
    #expect(text([.screenRecording]) == "Timbro precisa de permissão: áudio da reunião")
    #expect(
      text([.microphone, .systemAudio])
        == "Timbro precisa de permissão: microfone e áudio da reunião")
  }

  @Test("a falha usa o mesmo título do painel, sem repetir o texto técnico")
  func failureUsesThePanelTitle() {
    #expect(
      StateAnnouncement(state: .failed(reason: .capture("tap"), recoverable: true))?.text
        == "Timbro, não foi possível gravar")
    #expect(
      StateAnnouncement(state: .failed(reason: .transcription("x"), recoverable: true))?.text
        == "Timbro, não foi possível transcrever")
    #expect(
      StateAnnouncement(state: .failed(reason: .export("x"), recoverable: false))?.text
        == "Timbro, não foi possível salvar")
  }

  @Test("o progresso não gera anúncio novo, mas uma etapa nova gera")
  func keyIgnoresProgressButNotStep() {
    func key(_ state: SessionState) -> String? { StateAnnouncement(state: state)?.key }
    #expect(
      key(.processing(step: .transcribing, progress: 0.1))
        == key(.processing(step: .transcribing, progress: 0.9)))
    #expect(
      key(.processing(step: .transcribing, progress: 0.9))
        != key(.processing(step: .separatingVoices, progress: 0)))
    // O contador que anda não é uma transição.
    #expect(
      key(.recording(startedAt: Date(timeIntervalSince1970: 1)))
        == key(.recording(startedAt: Date(timeIntervalSince1970: 99))))
    // Pausar e retomar são transições diferentes.
    #expect(key(.paused(elapsed: 1)) != key(.recording(startedAt: .now)))
  }

  @Test("o motivo da pausa muda o anúncio e a chave")
  func pauseReasonChangesKey() {
    let user = StateAnnouncement(state: .paused(elapsed: 5), pauseReason: .user)
    let sleep = StateAnnouncement(state: .paused(elapsed: 5), pauseReason: .systemSleep)
    #expect(user?.key != sleep?.key)
    #expect(sleep?.priority == .high)
    #expect(user?.priority == .normal)
  }

  @Test("o aviso das gravações antigas apagadas também se anuncia")
  func retentionNotice() {
    let announcement = StateAnnouncement.notice(title: "Gravações antigas apagadas")
    #expect(announcement.text == "Timbro, gravações antigas apagadas")
    #expect(announcement.priority == .normal)
  }
}
