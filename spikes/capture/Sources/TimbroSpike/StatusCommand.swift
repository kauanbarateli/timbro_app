import AVFoundation
import CoreGraphics
import Foundation

/// Mostra o estado das permissões sem disparar nenhum pedido do macOS.
///
/// As consultas abaixo só leem o estado. O tap de processo não tem consulta: a única forma de saber
/// é gravar, e o `selftest` faz isso. O estado vale para o app que lançou este executável (o Terminal,
/// o Claude ou o TimbroSpike.app).
enum StatusCommand {
    static func run(_ args: [String]) throws {
        let parsed = try Arguments(args)
        try parsed.checkKnown([])

        let mic: String
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: mic = "concedida"
        case .denied: mic = "negada (Ajustes › Privacidade e Segurança › Microfone)"
        case .restricted: mic = "restrita pelo sistema"
        case .notDetermined: mic = "ainda não perguntada: o macOS vai perguntar na primeira gravação"
        @unknown default: mic = "desconhecida"
        }
        let screen = CGPreflightScreenCaptureAccess()
            ? "concedida"
            : "não concedida (o `sck` vai pedir; o tap de processo não precisa dela)"

        print("Permissões deste executável (sem pedir nada)")
        print("  Microfone ................ \(mic)")
        print("  Gravação de Tela (sck) ... \(screen)")
        print("  Áudio do sistema (tap) ... sem consulta; só o `selftest` ou um `record` mostram. Se a faixa remota sair muda, falta a permissão.")
    }
}
