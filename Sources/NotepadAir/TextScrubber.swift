import Foundation

enum TextScrubber {

    // Zero-width and directional characters that hitchhike in text copied
    // from Word, the web, and AI tools — including deliberate zero-width
    // watermarking. ZWJ (U+200D) and ZWNJ (U+200C) are deliberately kept:
    // emoji sequences and several scripts legitimately need them.
    private static let invisibles: Set<Character> = [
        "\u{200B}",  // zero-width space — the classic watermark char
        "\u{FEFF}",  // BOM / zero-width no-break space
        "\u{00AD}",  // soft hyphen
        "\u{2060}",  // word joiner
        "\u{180E}",  // mongolian vowel separator
        "\u{200E}", "\u{200F}",                          // LRM / RLM
        "\u{202A}", "\u{202B}", "\u{202C}", "\u{202D}", "\u{202E}",  // bidi embedding
        "\u{2066}", "\u{2067}", "\u{2068}", "\u{2069}",  // bidi isolates
    ]

    // Space look-alikes that break grep/code/CSV later.
    private static let spaceLikes: Set<Character> = [
        "\u{00A0}",  // no-break space
        "\u{202F}",  // narrow no-break space
        "\u{2007}",  // figure space
    ]

    // Typography → plain ASCII, for the explicit Clean Text command only
    // (pastes keep the author's punctuation; only invisibles are scrubbed).
    private static let typography: [Character: String] = [
        "\u{2018}": "'", "\u{2019}": "'", "\u{201A}": "'", "\u{201B}": "'",
        "\u{201C}": "\"", "\u{201D}": "\"", "\u{201E}": "\"", "\u{201F}": "\"",
        "\u{2013}": "-", "\u{2014}": "-", "\u{2212}": "-",
        "\u{2026}": "...",
    ]

    /// Applied automatically to every paste: removes invisible junk,
    /// normalizes space look-alikes. Visible characters are untouched.
    static func scrubInvisibles(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        for ch in text {
            if invisibles.contains(ch) { continue }
            out.append(spaceLikes.contains(ch) ? " " : ch)
        }
        return out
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
