import SwiftUI
import TimbroKit

/// A janela **Revisar falantes** (especificação, seção 10; ticket 10). À esquerda, os grupos de voz
/// com nome, número de falas e o que falta decidir. À direita, o grupo escolhido: o nome, a
/// sugestão, o trecho para ouvir e as falas, cada uma com um menu para movê-la a outro falante.
///
/// Teclado: setas entre os grupos, Espaço toca o trecho, Return confirma, ⌘S salva, Esc sai. Cada
/// tecla chama o método de mesmo nome em `ReviewModel`, que é quem tem os testes.
struct ReviewView: View {
  @Bindable var model: ReviewModel

  @FocusState private var focus: Field?
  /// Mostra só as falas que pedem decisão, em vez de todas as do grupo.
  @State private var showsOnlyFlagged: Bool

  enum Field: Hashable { case groups, name }

  init(model: ReviewModel) {
    self.model = model
    // Com falas em dúvida no grupo, elas vêm primeiro: é onde a pessoa precisa decidir.
    _showsOnlyFlagged = State(initialValue: (model.selectedGroup?.flaggedCount ?? 0) > 0)
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        groupList
          .frame(width: 252)
        Rectangle().fill(Palette.hairline).frame(width: 1)
        detail
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
      Rectangle().fill(Palette.hairline).frame(height: 1)
      footer
    }
    // Com a escolha do motor por cima, a revisão não responde nem ao teclado nem ao VoiceOver.
    .disabled(model.isChoosingEngine)
    .accessibilityHidden(model.isChoosingEngine)
    .overlay {
      if model.isChoosingEngine { ReviewEngineChoice(model: model) }
    }
    .background(Palette.panel)
    .environment(\.colorScheme, .dark)
    .onAppear { focus = .groups }
    // Setas e Espaço valem em qualquer lugar da janela, menos enquanto se digita um nome.
    .onKeyPress(.downArrow) { handleKey { model.selectNext() } }
    .onKeyPress(.upArrow) { handleKey { model.selectPrevious() } }
    .onKeyPress(.space) { handleKey { model.togglePlayback() } }
    .onChange(of: model.selectedGroupID) {
      showsOnlyFlagged = (model.selectedGroup?.flaggedCount ?? 0) > 0
    }
    .onChange(of: model.announcement) { _, text in
      if let text { AccessibilityNotification.Announcement(text).post() }
    }
    .alert("Sair sem salvar a revisão?", isPresented: leaveBinding) {
      Button("Continuar revisando", role: .cancel) { model.cancelLeave() }
      Button("Sair sem salvar", role: .destructive) { model.confirmLeave() }
    } message: {
      Text("As correções feitas não serão salvas. O arquivo atual continua como está.")
    }
  }

  private func handleKey(_ action: () -> Void) -> KeyPress.Result {
    guard focus != .name, !model.isChoosingEngine else { return .ignored }
    action()
    return .handled
  }

  private var leaveBinding: Binding<Bool> {
    Binding(get: { model.isConfirmingLeave }, set: { if !$0 { model.cancelLeave() } })
  }

  // MARK: Grupos

  private var groupList: some View {
    ScrollView {
      VStack(spacing: 2) {
        ForEach(model.groups) { group in
          ReviewGroupRow(
            group: group, isSelected: group.id == model.selectedGroupID,
            hasKeyboardFocus: focus == .groups
          ) {
            model.select(group.id)
            focus = .groups
          }
        }
      }
      .padding(10)
    }
    .focusable()
    .focused($focus, equals: .groups)
    .focusEffectDisabled()
    .accessibilityLabel("Grupos de voz")
  }

  // MARK: Detalhe

  @ViewBuilder
  private var detail: some View {
    if let group = model.selectedGroup {
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          heading(group)
          nameRow(group)
          if let description = group.suggestionDescription {
            Text(description)
              .font(.system(size: 12))
              .foregroundStyle(Palette.secondaryText)
              .padding(.top, 10)
              .accessibilityLabel(description)
          }
          listenRow(group)
          utterances(group)
        }
        .padding(.horizontal, 28)
        .padding(.top, 26)
        .padding(.bottom, 22)
      }
      .accessibilityLabel("Detalhes do grupo \(group.number)")
    } else {
      Text("Não há falantes para revisar.")
        .font(.system(size: 13))
        .foregroundStyle(Palette.secondaryText)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  private func heading(_ group: ReviewGroup) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(group.displayName)
        .font(.system(size: 22, weight: .semibold))
        .foregroundStyle(.white)
        .lineLimit(1)
        .truncationMode(.tail)
        .accessibilityAddTraits(.isHeader)
      Text(summary(of: group))
        .font(.system(size: 12.5))
        .foregroundStyle(Palette.secondaryText)
    }
  }

  private func summary(of group: ReviewGroup) -> String {
    var text = group.utteranceCount == 1 ? "1 fala" : "\(group.utteranceCount) falas"
    if group.flaggedCount > 0 { text += " · \(group.flaggedCount) para conferir" }
    return text
  }

  // MARK: Nome

  private func nameRow(_ group: ReviewGroup) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        TextField(
          "Nome", text: $model.nameDraft,
          prompt: Text(group.displayName).foregroundStyle(Palette.secondaryText)
        )
        .textFieldStyle(.plain)
        .font(.system(size: 13.5))
        .foregroundStyle(.white)
        .darkFieldColors()
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(Palette.control, in: .rect(cornerRadius: 8))
        .contrastBorder(radius: 8)
        .focused($focus, equals: .name)
        .onSubmit { model.confirmSelected() }
        .accessibilityLabel("Nome do grupo \(group.number)")

        Button("Confirmar") { model.confirmSelected() }
          .buttonStyle(PrimaryButtonStyle())
          .frame(width: 104)
          .keyboardShortcut(.defaultAction)
          .disabled(!canConfirm(group))
          .opacity(canConfirm(group) ? 1 : 0.4)
          .accessibilityHint("Aceita a sugestão ou o nome digitado")
      }

      let options = Array(model.nameOptions.prefix(8))
      if !options.isEmpty {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 6) {
            ForEach(options, id: \.self) { name in
              Button(name) { model.choose(name: name) }
                .buttonStyle(NameChipStyle())
            }
          }
        }
        .accessibilityLabel("Nomes sugeridos")
      }
    }
    .padding(.top, 20)
  }

  /// **Confirmar** vale quando há o que confirmar: um nome digitado que ainda não é o do grupo, ou
  /// uma sugestão que ainda não foi aceita.
  private func canConfirm(_ group: ReviewGroup) -> Bool {
    let typed = model.nameDraft.trimmingCharacters(in: .whitespaces)
    if !typed.isEmpty { return !(group.isConfirmed && typed == group.displayName) }
    return group.hasConfirmableSuggestion
  }

  // MARK: Trecho

  private func listenRow(_ group: ReviewGroup) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 12) {
        Button {
          model.togglePlayback()
        } label: {
          HStack(spacing: 7) {
            Image(systemName: model.isPlaying ? "stop.fill" : "play.fill")
              .font(.system(size: 11))
              .accessibilityHidden(true)
            Text(model.isPlaying ? "Parar" : "Ouvir trecho")
          }
          .padding(.horizontal, 14)
        }
        .buttonStyle(ListenButtonStyle())
        .disabled(!model.canPlay)
        .accessibilityHint("Toca a fala mais longa do grupo")

        if let clip = model.selectedClip {
          Text("\(Int(clip.duration.rounded())) s da fala mais longa")
            .font(.system(size: 12))
            .foregroundStyle(Palette.secondaryText)
        } else {
          Text(model.remoteTrack == nil ? "O áudio desta sessão não está mais no Mac." : "")
            .font(.system(size: 12))
            .foregroundStyle(Palette.secondaryText)
        }
      }
      if let error = model.playbackError {
        Text(error).font(.system(size: 12)).foregroundStyle(Palette.secondaryText)
      }
    }
    .padding(.top, 18)
  }

  // MARK: Falas

  @ViewBuilder
  private func utterances(_ group: ReviewGroup) -> some View {
    let all = model.selectedUtterances
    let flagged = all.filter(Review.isPending)
    let shown = showsOnlyFlagged && !flagged.isEmpty ? flagged : all

    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text("Falas do grupo")
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(.white)
          .accessibilityAddTraits(.isHeader)
        Spacer()
        if !flagged.isEmpty {
          UtteranceFilter(
            showsOnlyFlagged: $showsOnlyFlagged, total: all.count, flagged: flagged.count)
        }
      }
      .padding(.top, 26)
      .padding(.bottom, 8)

      Rectangle().fill(Palette.hairline).frame(height: 1)

      if shown.isEmpty {
        Text("Este grupo ficou sem falas.")
          .font(.system(size: 12.5))
          .foregroundStyle(Palette.secondaryText)
          .padding(.top, 14)
      }
      VStack(spacing: 0) {
        ForEach(shown, id: \.id) { utterance in
          ReviewUtteranceRow(
            utterance: utterance, speakerName: group.displayName,
            targets: model.moveTargets(for: utterance),
            keep: { model.move(utterance.id, to: utterance.speakerID) },
            move: { model.move(utterance.id, to: $0) })
          Rectangle().fill(Palette.hairline).frame(height: 1)
        }
      }
    }
  }

  // MARK: Rodapé

  private var footer: some View {
    HStack(spacing: 10) {
      if !model.retranscriptionOptions.isEmpty {
        Button("Transcrever de novo…") { model.askRetranscription() }
          .buttonStyle(SecondaryButtonStyle())
          .frame(width: 184)
          .accessibilityHint("Escolhe outro motor para ouvir a mesma gravação")
      }
      if let note = model.document.replacementsNote {
        Text(note)
          .font(.system(size: 12))
          .foregroundStyle(Palette.secondaryText)
      }
      if model.hasChanges {
        Text("Correções por salvar")
          .font(.system(size: 12))
          .foregroundStyle(Palette.secondaryText)
      }
      Spacer()
      Button("Sair sem revisar") { model.requestLeave() }
        .buttonStyle(SecondaryButtonStyle())
        .frame(width: 138)
        .keyboardShortcut(.cancelAction)
      Button("Salvar revisão") { model.save() }
        .buttonStyle(PrimaryButtonStyle())
        .frame(width: 138)
        .keyboardShortcut("s", modifiers: .command)
    }
    .padding(.horizontal, 20)
    .frame(height: 62)
  }
}

// MARK: - Transcrever de novo (ticket 43)

/// A escolha do motor, por cima da revisão. As correções feitas até aqui vão junto.
private struct ReviewEngineChoice: View {
  let model: ReviewModel

  var body: some View {
    ZStack {
      Color.black.opacity(0.55)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 0) {
        Text("Transcrever de novo")
          .font(.system(size: 17, weight: .semibold))
          .foregroundStyle(.white)
          .accessibilityAddTraits(.isHeader)
        Text(
          "O texto novo vira a próxima versão do arquivo. Os nomes que você deu e as falas que moveu continuam."
        )
        .font(.system(size: 12.5))
        .foregroundStyle(Palette.secondaryText)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 10)
        VStack(spacing: 6) {
          ForEach(model.retranscriptionOptions) { option in
            let action: Action = { model.retranscribe(with: option.choice) }
            Button(action: action) { RetranscriptionOptionLabel(option: option) }
              .buttonStyle(ControlButtonStyle())
              .panelKeys(action)
              .accessibilityLabel(option.accessibilityLabel)
          }
        }
        .padding(.top, 18)
        HStack {
          Spacer()
          Button("Voltar") { model.cancelRetranscription() }
            .buttonStyle(SecondaryButtonStyle())
            .frame(width: 110)
            .keyboardShortcut(.cancelAction)
        }
        .padding(.top, 18)
      }
      .padding(22)
      .frame(width: 400)
      .background(Palette.panel, in: .rect(cornerRadius: 14))
      .overlay(RoundedRectangle(cornerRadius: 14).stroke(Palette.controlHover, lineWidth: 1))
      .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
      .accessibilityElement(children: .contain)
      .accessibilityLabel("Escolha do motor")
    }
  }
}

// MARK: - Peças

/// Uma linha da lista de grupos: nome, número de falas e se o nome já foi confirmado.
private struct ReviewGroupRow: View {
  let group: ReviewGroup
  let isSelected: Bool
  let hasKeyboardFocus: Bool
  let action: () -> Void

  @State private var isHovering = false

  var body: some View {
    Button(action: action) {
      HStack(alignment: .center, spacing: 10) {
        VStack(alignment: .leading, spacing: 3) {
          Text(group.displayName)
            .font(.system(size: 13.5, weight: .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .truncationMode(.tail)
          Text(subtitle)
            .font(.system(size: 11.5))
            .foregroundStyle(Palette.secondaryText)
            .lineLimit(1)
        }
        Spacer(minLength: 0)
        Image(systemName: group.isConfirmed ? "checkmark.circle.fill" : "circle.dashed")
          .font(.system(size: 13))
          .foregroundStyle(group.isConfirmed ? .white : Palette.secondaryText)
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 9)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(background, in: .rect(cornerRadius: 8))
      .contrastBorder(radius: 8, isWanted: isSelected)
      .overlay {
        if isSelected && hasKeyboardFocus {
          // Com o contorno de Aumentar Contraste, o foco precisa ser mais forte que ele.
          RoundedRectangle(cornerRadius: 8).strokeBorder(
            .white.opacity(IncreaseContrast.shared.isOn ? 1 : 0.55),
            lineWidth: IncreaseContrast.shared.isOn ? 2 : 1)
        }
      }
      .contentShape(.rect(cornerRadius: 8))
    }
    .buttonStyle(.plain)
    .onHover { isHovering = $0 }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(group.accessibilityLabel)
    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
  }

  private var subtitle: String {
    var text = group.utteranceCount == 1 ? "1 fala" : "\(group.utteranceCount) falas"
    if group.flaggedCount > 0 { text += " · \(group.flaggedCount) para conferir" }
    return text
  }

  private var background: Color {
    if isSelected { return Palette.control }
    return isHovering ? Palette.control.opacity(0.55) : .clear
  }
}

/// Uma fala do grupo: o tempo, o texto, as marcas e o menu para movê-la.
private struct ReviewUtteranceRow: View {
  let utterance: Utterance
  let speakerName: String
  let targets: [Speaker]
  let keep: () -> Void
  let move: (SpeakerID) -> Void

  @Environment(\.isOffscreenRender) private var isOffscreenRender

  private var isPending: Bool { Review.isPending(utterance) }

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 14) {
      // O tempo, o texto e as marcas são um elemento só para o VoiceOver; os botões ficam à parte.
      HStack(alignment: .firstTextBaseline, spacing: 14) {
        Text(ElapsedFormat.hoursMinutesSeconds(utterance.start))
          .font(.system(size: 11.5).monospacedDigit())
          .foregroundStyle(Palette.secondaryText)
          .frame(width: 58, alignment: .leading)

        VStack(alignment: .leading, spacing: 6) {
          Text(utterance.text)
            .font(.system(size: 13))
            .foregroundStyle(.white)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
          if !utterance.replacements.isEmpty {
            Text("Termos: \(utterance.replacements.summary)")
              .font(.system(size: 11))
              .foregroundStyle(Palette.secondaryText)
              .fixedSize(horizontal: false, vertical: true)
          }
          if !marks.isEmpty {
            HStack(spacing: 6) {
              ForEach(marks, id: \.self) { mark in
                Text(mark)
                  .font(.system(size: 11))
                  .foregroundStyle(Palette.secondaryText)
                  .padding(.horizontal, 7)
                  .padding(.vertical, 2)
                  .overlay(
                    Capsule().strokeBorder(Palette.secondaryText.opacity(0.45), lineWidth: 1))
              }
            }
          }
        }
      }
      .accessibilityElement(children: .combine)
      .accessibilityLabel(accessibilityLabel)

      Spacer(minLength: 8)

      // Tanto a voz incerta quanto a sobreposição pedem uma decisão: ficar onde está também é uma.
      if isPending {
        Button("Manter aqui", action: keep)
          .buttonStyle(NameChipStyle())
          .accessibilityHint("Mantém esta fala em \(speakerName)")
      }
      menu
    }
    .padding(.vertical, 11)
  }

  /// Com várias falas na lista, só "Mover fala" não diz qual: o tempo diz.
  private var moveTitle: String {
    "Mover a fala de \(ElapsedFormat.hoursMinutesSeconds(utterance.start))"
  }

  private var marks: [String] {
    var marks: [String] = []
    if utterance.flags.contains(.uncertainVoice) { marks.append("voz incerta") }
    if utterance.flags.contains(.overlap) { marks.append("falas sobrepostas") }
    if utterance.flags.contains(.reassigned) { marks.append("decidida") }
    return marks
  }

  private var accessibilityLabel: String {
    let time = ElapsedFormat.hoursMinutesSeconds(utterance.start)
    let flags = marks.isEmpty ? "" : ". \(marks.joined(separator: ", "))"
    let terms =
      utterance.replacements.isEmpty ? "" : ". Termos: \(utterance.replacements.spokenSummary)"
    return "\(time), \(speakerName): \(utterance.text)\(flags)\(terms)"
  }

  @ViewBuilder
  private var menu: some View {
    if isOffscreenRender {
      // O `ImageRenderer` não desenha o `Menu` do AppKit.
      MoveGlyph()
    } else {
      Menu {
        Section("Mover para") {
          ForEach(targets, id: \.id.rawValue) { speaker in
            Button(speaker.displayName) { move(speaker.id) }
          }
        }
      } label: {
        MoveGlyph()
      }
      .menuStyle(.borderlessButton)
      .menuIndicator(.hidden)
      .fixedSize()
      // O menu sem borda do sistema desenha só os três pontos, sem o fundo de `MoveGlyph`: com
      // **Aumentar Contraste**, o contorno cerca a área em que se clica (20 × 14 pt).
      .contrastBorder(radius: 5)
      .accessibilityLabel(moveTitle)
      .accessibilityHint("Escolhe outro falante para esta fala")
    }
  }
}

/// O botão de três pontos da fala.
private struct MoveGlyph: View {
  var body: some View {
    Image(systemName: "ellipsis")
      .font(.system(size: 12, weight: .semibold))
      .foregroundStyle(.white)
      .frame(width: 30, height: 26)
      .background(Palette.control, in: .rect(cornerRadius: 7))
      .contentShape(.rect(cornerRadius: 7))
  }
}

/// Pílula cinza de uma ação curta: um nome do autocompletar, **Manter aqui**.
private struct NameChipStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    ControlSurface(
      isPressed: configuration.isPressed,
      content: configuration.label
        .font(.system(size: 12))
        .foregroundStyle(.white)
        .padding(.horizontal, 11)
        .frame(height: 26)
        .fixedSize())
  }
}

/// **Todas / Para conferir**: duas pílulas como as da janela, no lugar do controle segmentado do
/// sistema, que saía da paleta. A escolhida tem o fundo cinza; a outra fica só com o texto. Para o
/// VoiceOver continua sendo o controle segmentado, de nome **Falas**.
private struct UtteranceFilter: View {
  @Binding var showsOnlyFlagged: Bool
  let total: Int
  let flagged: Int

  var body: some View {
    HStack(spacing: 4) {
      option(allTitle, flaggedOnly: false)
      option(flaggedTitle, flaggedOnly: true)
    }
    .accessibilityRepresentation {
      Picker("Falas", selection: $showsOnlyFlagged) {
        Text(allTitle).tag(false)
        Text(flaggedTitle).tag(true)
      }
      .pickerStyle(.segmented)
    }
  }

  private var allTitle: String { "Todas (\(total))" }
  private var flaggedTitle: String { "Para conferir (\(flagged))" }

  private func option(_ title: String, flaggedOnly: Bool) -> some View {
    Button(title) { showsOnlyFlagged = flaggedOnly }
      .buttonStyle(FilterPillStyle(isSelected: showsOnlyFlagged == flaggedOnly))
  }
}

private struct FilterPillStyle: ButtonStyle {
  let isSelected: Bool

  func makeBody(configuration: Configuration) -> some View {
    FilterPill(
      isSelected: isSelected, isPressed: configuration.isPressed, label: configuration.label)
  }
}

/// A pílula do filtro, com as medidas de `NameChipStyle`. Sem escolha, o fundo só aparece sob o
/// ponteiro, mais fraco que o da escolhida.
private struct FilterPill<Label: View>: View {
  let isSelected: Bool
  let isPressed: Bool
  let label: Label
  @State private var isHovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.panelStyle) private var style

  var body: some View {
    label
      .font(.system(size: 12))
      .foregroundStyle(isSelected ? .white : Palette.secondaryText)
      .padding(.horizontal, 11)
      .frame(height: 26)
      .fixedSize()
      .background(background, in: .rect(cornerRadius: style.controlRadius))
      .contrastBorder(radius: style.controlRadius, isWanted: isSelected)
      .contentShape(.rect(cornerRadius: style.controlRadius))
      .scaleEffect(isPressed && !reduceMotion ? 0.97 : 1)
      .animation(.easeOut(duration: 0.12), value: isPressed)
      .animation(.easeOut(duration: 0.12), value: isHovering)
      .onHover { isHovering = $0 }
  }

  private var background: Color {
    if isSelected { return Palette.control }
    return isHovering ? Palette.control.opacity(0.55) : .clear
  }
}

/// **Ouvir trecho**: o botão cinza com o triângulo de tocar.
private struct ListenButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    ControlSurface(
      isPressed: configuration.isPressed,
      content: configuration.label
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(.white)
        .frame(height: 32))
  }
}
