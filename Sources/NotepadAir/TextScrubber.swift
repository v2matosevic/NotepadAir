import Foundation

enum TextScrubber {

    // Zero-width and directional characters that hitchhike in text copied
    // from Word, the web, and AI tools, including deliberate zero-width
    // watermarking. ZWJ (U+200D) and ZWNJ (U+200C) are deliberately kept:
    // emoji sequences and several scripts legitimately need them.
    // U+FFFC is the stand-in a rich document leaves where an image was.
    private static func isInvisible(_ value: UInt32) -> Bool {
        switch value {
        case 0x200B, 0xFEFF, 0x00AD, 0x2060, 0x180E, 0xFFFC,
             0x200E, 0x200F, 0x202A...0x202E, 0x2066...0x2069: return true
        default: return false
        }
    }

    // Typography → plain ASCII, for the explicit Clean Text command only
    // (pastes keep the author's punctuation; only invisibles are scrubbed).
    private static let typography: [Character: String] = [
        "\u{2018}": "'", "\u{2019}": "'", "\u{201A}": "'", "\u{201B}": "'",
        "\u{201C}": "\"", "\u{201D}": "\"", "\u{201E}": "\"", "\u{201F}": "\"",
        "\u{2013}": "-", "\u{2014}": "-", "\u{2212}": "-",
        "\u{2026}": "...",
    ]

    /// Applied automatically to everything pasted or dropped: removes invisible
    /// junk, and brings space and line-break look-alikes and split accents
    /// (PDFs store "č" as "c" plus a mark) down to one plain form.
    static func scrubInvisibles(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        out.reserveCapacity(text.unicodeScalars.count)
        var previousWasReturn = false
        for scalar in text.unicodeScalars {
            let value = scalar.value
            defer { previousWasReturn = value == 0x0D }
            if isInvisible(value) { continue }
            switch value {
            case 0x0A where previousWasReturn: continue
            case 0x0D, 0x2028, 0x2029, 0x0085, 0x000B, 0x000C: out.append("\n")
            case 0x00A0, 0x202F, 0x2000...0x200A, 0x205F, 0x3000: out.append(" ")
            default: out.append(scalar)
            }
        }
        return String(out).precomposedStringWithCanonicalMapping
    }

    /// Edit ▸ Clean Text: invisibles scrub plus smart quotes, dashes and
    /// ellipses down to plain ASCII.
    static func deepClean(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for ch in scrubInvisibles(text) {
            if let plain = typography[ch] {
                out += plain
            } else {
                out.append(ch)
            }
        }
        return out
    }
}
