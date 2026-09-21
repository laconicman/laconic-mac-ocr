/// Comparing text the way OCR gets it wrong.
enum OCRText {
    /// Latin letters OCR returns for Cyrillic look-alikes: «ИСП РАН» comes back as «ИСП PAH».
    private static let lookalikes: [Character: Character] = [
        "a": "а", "c": "с", "e": "е", "h": "н", "k": "к", "m": "м",
        "n": "п", "o": "о", "p": "р", "t": "т", "x": "х", "y": "у",
    ]

    /// A key under which two readings of the same short text are equal: lower-cased, letters and
    /// digits only, Latin look-alikes folded onto Cyrillic. Both sides fold the same way, so it
    /// works for Latin text too.
    static func matchKey(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber }.map { lookalikes[$0] ?? $0 })
    }
}
