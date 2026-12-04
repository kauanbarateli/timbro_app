#if DEBUG
  import AppKit
  import TimbroKit

  /// Ganchos de depuração da acessibilidade (ticket 19), no estilo do `dump-state`: despejam o que
  /// o VoiceOver enxerga e mandam teclas às janelas, sem a permissão de acessibilidade do macOS.
  ///
  /// - `com.kauanbarateli.timbro.debug.dump-accessibility` (userInfo `path`): grava num JSON a
  ///   árvore de acessibilidade de cada janela do Timbro (ícone, controles, revisão e
  ///   configurações), com papel, rótulo, valor, dica, foco, seleção e filhos de cada elemento. É a
  ///   mesma árvore que o VoiceOver percorre, lida de dentro do processo.
  /// - `com.kauanbarateli.timbro.debug.a11y` (userInfo `action`, `value`): `key` com `value`
  ///   `tab`, `backtab`, `return`, `space`, `escape`, `down`, `up`, `left`, `right` ou `type:<texto>`
  ///   entrega a tecla à janela que tem o teclado, pelo mesmo caminho de uma tecla de verdade
  ///   (`NSWindow.sendEvent`). `post`, com as mesmas teclas, põe a tecla na fila de eventos do app, de
  ///   onde um menu aberto a lê. `press` com `value` `<janela>:<rótulo>` aciona o elemento com esse
  ///   rótulo, como o VoiceOver faria. `field` com `value` `<janela>` põe o teclado no campo de texto
  ///   dela, como um clique nele: numa janela comum sem o app ativo o Tab não chega lá. `snapshot`
  ///   com `value` `<janela>:<arquivo.png>` salva a janela como está, com o anel de foco (a de
  ///   Ajustes, com a moldura e a barra lateral).
  ///   `announcements` não existe aqui: os anúncios saem no `dump-state`.
  @MainActor
  enum AccessibilityDebug {
    private static let prefix = "com.kauanbarateli.timbro.debug."

    typealias Windows = @MainActor () -> [(name: String, window: NSWindow)]

    static func install(windows: @escaping Windows) {
      let center = DistributedNotificationCenter.default()
      center.addObserver(forName: .init(prefix + "dump-accessibility"), object: nil, queue: .main) {
        note in
        guard let path = note.userInfo?["path"] as? String else { return }
        MainActor.assumeIsolated {
          let tree = dump(windows: windows())
          if let data = try? JSONSerialization.data(
            withJSONObject: tree, options: [.prettyPrinted, .sortedKeys])
          {
            try? data.write(to: URL(fileURLWithPath: path))
          }
        }
      }
      center.addObserver(forName: .init(prefix + "a11y"), object: nil, queue: .main) { note in
        guard let action = note.userInfo?["action"] as? String else { return }
        let value = (note.userInfo?["value"] as? String) ?? ""
        MainActor.assumeIsolated {
          switch action {
          case "key": send(key: value, among: windows())
          case "post": send(key: value, among: windows(), throughQueue: true)
          case "press": press(value, among: windows())
          case "field": focusField(value, among: windows())
          case "snapshot": snapshot(value, among: windows())
          default: Log.ui.error("Ação de acessibilidade desconhecida")
          }
        }
      }
    }

    // MARK: Captura

    /// `<janela>:<arquivo.png>`: desenha o conteúdo da janela (`icon`, `controls`, `review` ou
    /// `settings`) como está, com o foco do teclado e o anel que ele desenha. Serve para ver o anel
    /// de foco, que o `--render-states` não mostra: fora da tela nada tem foco.
    private static func snapshot(
      _ value: String, among windows: [(name: String, window: NSWindow)]
    ) {
      guard let separator = value.firstIndex(of: ":") else { return }
      let name = String(value[..<separator])
      let path = String(value[value.index(after: separator)...])
      guard let window = windows.first(where: { $0.name == name })?.window else { return }
      // A janela de Ajustes tem a barra lateral de vidro, que o `cacheDisplay` não desenha: ela sai
      // inteira pelo desenho dela.
      if window.contentViewController is SettingsSplitViewController {
        if let image = SettingsSnapshot.image(of: window, scale: 2) {
          _ = SettingsSnapshot.write(image, to: URL(fileURLWithPath: path))
        }
        return
      }
      guard let view = window.contentView,
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
      else { return }
      view.cacheDisplay(in: view.bounds, to: rep)
      if let data = rep.representation(using: .png, properties: [:]) {
        try? data.write(to: URL(fileURLWithPath: path))
      }
    }

    // MARK: Teclas

    /// A janela que recebe a tecla: a que é a chave, entre as do Timbro. Um painel que não ativa o
    /// app é a chave sem que o app seja o ativo, então o `NSApp.keyWindow` pode não vê-lo.
    ///
    /// Uma janela comum (revisão, configurações) só vira a chave com o app ativo, e um agente não
    /// consegue ativar o Timbro quando outro app segura o primeiro plano. Sem chave, a tecla vai à
    /// janela comum visível: o `sendEvent` entrega do mesmo jeito, e o `isKey` do `dump-accessibility`
    /// continua dizendo a verdade sobre quem tem o teclado de fato.
    private static func keyWindow(among windows: [(name: String, window: NSWindow)]) -> NSWindow? {
      if let key = windows.first(where: { $0.window.isKeyWindow }) { return key.window }
      return windows.first { $0.window.isVisible && !($0.window is NSPanel) }?.window
    }

    /// `throughQueue` põe os eventos na fila do app em vez de entregá-los à janela: é de lá que um
    /// menu aberto, no laço de eventos dele, os lê.
    private static func send(
      key: String, among windows: [(name: String, window: NSWindow)], throughQueue: Bool = false
    ) {
      guard let window = keyWindow(among: windows) else {
        Log.ui.info("Nenhuma janela do Timbro tem o teclado")
        return
      }
      func deliver(_ characters: String, _ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags) {
        for event in keyEvents(characters, keyCode, modifiers, window: window) {
          if throughQueue {
            NSApp.postEvent(event, atStart: false)
          } else {
            window.sendEvent(event)
          }
        }
      }
      if key.hasPrefix("type:") {
        for character in key.dropFirst("type:".count) {
          deliver(String(character), 0, [])
        }
        return
      }
      let arrows: [String: (UInt16, Int)] = [
        "left": (123, NSLeftArrowFunctionKey), "right": (124, NSRightArrowFunctionKey),
        "down": (125, NSDownArrowFunctionKey), "up": (126, NSUpArrowFunctionKey),
      ]
      switch key {
      case "tab": deliver("\t", 48, [])
      case "backtab": deliver("\u{19}", 48, [.shift])
      case "return": deliver("\r", 36, [])
      case "space": deliver(" ", 49, [])
      case "escape": deliver("\u{1b}", 53, [])
      default:
        if let (code, function) = arrows[key], let scalar = UnicodeScalar(function) {
          deliver(String(Character(scalar)), code, [.numericPad, .function])
        } else {
          Log.ui.error("Tecla de depuração desconhecida")
        }
      }
    }

    private static func keyEvents(
      _ characters: String, _ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags, window: NSWindow
    ) -> [NSEvent] {
      [NSEvent.EventType.keyDown, .keyUp].compactMap { type in
        NSEvent.keyEvent(
          with: type, location: .zero, modifierFlags: modifiers,
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, characters: characters, charactersIgnoringModifiers: characters,
          isARepeat: false, keyCode: keyCode)
      }
    }

    // MARK: Acionar

    /// `<janela>:<rótulo>`: aciona o primeiro elemento da janela com esse rótulo ou título.
    private static func press(_ value: String, among windows: [(name: String, window: NSWindow)]) {
      guard let separator = value.firstIndex(of: ":") else { return }
      let name = String(value[..<separator])
      let label = String(value[value.index(after: separator)...])
      guard let view = windows.first(where: { $0.name == name })?.window.contentView,
        let element = find(label, in: view, depth: 0)
      else {
        Log.ui.error("Não achei o elemento a acionar")
        return
      }
      _ = readBool(element, "accessibilityPerformPress")
    }

    private static func find(_ label: String, in element: Any, depth: Int) -> NSObject? {
      guard depth < maxDepth, let object = element as? NSObject else { return nil }
      let names = ["accessibilityLabel", "accessibilityTitle"].compactMap { selector in
        let value = read(object, selector)
        return (value as? NSAttributedString)?.string ?? value as? String
      }
      if names.contains(label) { return object }
      for child in read(object, "accessibilityChildren") as? [Any] ?? [] {
        if let found = find(label, in: child, depth: depth + 1) { return found }
      }
      return nil
    }

    // MARK: Campo

    /// `<janela>`: o primeiro campo de texto editável dela vira o primeiro respondedor. O painel e a
    /// revisão têm um só, o do nome.
    private static func focusField(
      _ name: String, among windows: [(name: String, window: NSWindow)]
    ) {
      guard let window = windows.first(where: { $0.name == name })?.window,
        let field = textField(in: window.contentView)
      else {
        Log.ui.error("Não achei um campo de texto")
        return
      }
      window.makeFirstResponder(field)
    }

    private static func textField(in view: NSView?) -> NSTextField? {
      if let field = view as? NSTextField, field.isEditable { return field }
      for subview in view?.subviews ?? [] {
        if let field = textField(in: subview) { return field }
      }
      return nil
    }

    // MARK: Árvore

    static func dump(windows: [(name: String, window: NSWindow)]) -> [String: Any] {
      var result: [String: Any] = [:]
      for (name, window) in windows {
        result[name] =
          [
            "title": window.title,
            "label": window.accessibilityLabel() ?? "",
            "isKey": window.isKeyWindow,
            "isVisible": window.isVisible,
            "firstResponder": window.firstResponder.map { String(describing: type(of: $0)) } ?? "",
            "content": window.contentView.map { node($0, depth: 0) } ?? [:],
          ] as [String: Any]
      }
      return result
    }

    private static let maxDepth = 14

    /// Os filhos de acessibilidade de um elemento ou vista, na ordem que o VoiceOver os lê.
    private static func children(of element: Any?, depth: Int) -> [[String: Any]] {
      guard depth < maxDepth, let object = element as? NSObject else { return [] }
      guard let list = read(object, "accessibilityChildren") as? [Any] else { return [] }
      return list.prefix(300).map { node($0, depth: depth + 1) }
    }

    private static func node(_ element: Any, depth: Int) -> [String: Any] {
      guard let object = element as? NSObject else { return ["description": "\(element)"] }
      var info: [String: Any] = ["class": String(describing: type(of: object))]
      func put(_ key: String, _ selector: String) {
        guard let value = read(object, selector) else { return }
        // O título e o valor do SwiftUI vêm como texto com atributos: só o texto interessa.
        let text = (value as? NSAttributedString)?.string ?? value as? String ?? "\(value)"
        if !text.isEmpty { info[key] = text }
      }
      put("role", "accessibilityRole")
      put("subrole", "accessibilitySubrole")
      put("label", "accessibilityLabel")
      put("title", "accessibilityTitle")
      put("value", "accessibilityValue")
      put("help", "accessibilityHelp")
      put("identifier", "accessibilityIdentifier")
      if let focused = readBool(object, "isAccessibilityFocused") { info["focused"] = focused }
      if let selected = readBool(object, "isAccessibilitySelected") { info["selected"] = selected }
      if let enabled = readBool(object, "isAccessibilityEnabled") { info["enabled"] = enabled }
      if let hidden = readBool(object, "isAccessibilityElement") { info["isElement"] = hidden }
      let kids = children(of: object, depth: depth)
      if !kids.isEmpty { info["children"] = kids }
      return info
    }

    /// Lê uma propriedade de acessibilidade por nome. Os elementos do SwiftUI não são tipos que o
    /// Swift enxergue, então a leitura é dinâmica, só quando o objeto responde ao seletor.
    private static func read(_ object: NSObject, _ selector: String) -> Any? {
      let sel = NSSelectorFromString(selector)
      guard object.responds(to: sel) else { return legacyRead(object, selector) }
      return object.perform(sel)?.takeUnretainedValue()
    }

    /// As linhas de uma tabela do AppKit (a barra lateral de Ajustes) só respondem à API antiga.
    private static let legacyAttributes = [
      "accessibilityRole": "AXRole", "accessibilitySubrole": "AXSubrole",
      "accessibilityChildren": "AXChildren", "isAccessibilitySelected": "AXSelected",
    ]

    private static func legacyRead(_ object: NSObject, _ selector: String) -> Any? {
      let attribute = NSSelectorFromString("accessibilityAttributeValue:")
      guard let name = legacyAttributes[selector], object.responds(to: attribute) else {
        return nil
      }
      return object.perform(attribute, with: name)?.takeUnretainedValue()
    }

    private static func readBool(_ object: NSObject, _ selector: String) -> Bool? {
      let sel = NSSelectorFromString(selector)
      guard object.responds(to: sel), let method = object.method(for: sel) else {
        return (legacyRead(object, selector) as? NSNumber)?.boolValue
      }
      typealias Getter = @convention(c) (AnyObject, Selector) -> Bool
      return unsafeBitCast(method, to: Getter.self)(object, sel)
    }
  }

  extension NSWindow {
    /// Do campo em edição nesta janela, em sRGB: a cor do cursor e o fundo que o texto selecionado
    /// ganha. Vazias sem campo em edição.
    var debugFieldColors: [String: Any] {
      let editor = firstResponder as? NSTextView
      let selection = editor?.selectedTextAttributes[.backgroundColor] as? NSColor
      return [
        "fieldCaret": editor.map { Self.debugHex($0.insertionPointColor) } ?? "",
        "fieldSelection": selection.map(Self.debugHex) ?? "",
      ]
    }

    private static func debugHex(_ color: NSColor) -> String {
      guard let color = color.usingColorSpace(.sRGB) else { return "" }
      let parts = [color.redComponent, color.greenComponent, color.blueComponent]
      return "#" + parts.map { String(format: "%02X", Int(($0 * 255).rounded())) }.joined()
    }
  }
#endif
