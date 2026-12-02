import Foundation

/// Normalização do texto para o WER: minúsculas, sem pontuação, números pequenos por extenso.
/// Os acentos ficam, porque errar o acento é erro de transcrição em pt-BR.
public enum TextNormalizer {
    private static let units = ["zero", "um", "dois", "três", "quatro", "cinco", "seis", "sete", "oito", "nove", "dez",
                                "onze", "doze", "treze", "catorze", "quinze", "dezesseis", "dezessete", "dezoito", "dezenove"]
    private static let tens = ["", "", "vinte", "trinta", "quarenta", "cinquenta", "sessenta", "setenta", "oitenta", "noventa"]

    /// Palavras normalizadas do texto.
    public static func words(_ text: String) -> [String] {
        var out: [String] = []
        var current = ""
        func flush() {
            guard !current.isEmpty else { return }
            out.append(contentsOf: expand(current))
            current = ""
        }
        for ch in text.lowercased().unicodeScalars {
            if CharacterSet.letters.contains(ch) || CharacterSet.decimalDigits.contains(ch) || CharacterSet.nonBaseCharacters.contains(ch) {
                current.unicodeScalars.append(ch)
            } else {
                flush()
            }
        }
        flush()
        return out
    }

    /// Mesmas palavras, sem acentos. Usado para conferir nomes e termos, onde importa reconhecer a palavra.
    public static func foldedWords(_ text: String) -> [String] {
        words(text).map { $0.folding(options: .diacriticInsensitive, locale: Locale(identifier: "pt_BR")) }
    }

    private static func expand(_ token: String) -> [String] {
        guard let n = Int(token), n >= 0, n < 100 else { return [token.precomposedStringWithCanonicalMapping] }
        if n < 20 { return [units[n]] }
        let t = tens[n / 10], u = n % 10
        return u == 0 ? [t] : [t, "e", units[u]]
    }
}
