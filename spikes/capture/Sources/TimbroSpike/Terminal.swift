import Darwin
import Foundation

/// Lê teclas sem esperar Enter, se a entrada for um terminal.
final class TerminalKeys: @unchecked Sendable {
    private var original = termios()
    private var active = false
    let isInteractive = isatty(STDIN_FILENO) == 1

    func start(_ handler: @escaping @Sendable (Character) -> Void) {
        guard isInteractive else { return }
        tcgetattr(STDIN_FILENO, &original)
        var raw = original
        raw.c_lflag &= ~tcflag_t(ICANON | ECHO)
        withUnsafeMutablePointer(to: &raw.c_cc) {
            $0.withMemoryRebound(to: cc_t.self, capacity: Int(NCCS)) {
                $0[Int(VMIN)] = 1
                $0[Int(VTIME)] = 0
            }
        }
        tcsetattr(STDIN_FILENO, TCSANOW, &raw)
        active = true
        DispatchQueue.global(qos: .userInitiated).async {
            var byte: UInt8 = 0
            while read(STDIN_FILENO, &byte, 1) == 1 {
                handler(Character(UnicodeScalar(byte)))
            }
        }
    }

    func restore() {
        guard active else { return }
        tcsetattr(STDIN_FILENO, TCSANOW, &original)
        active = false
    }
}
