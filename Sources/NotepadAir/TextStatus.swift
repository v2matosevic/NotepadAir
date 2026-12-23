import Foundation

/// Status bar numbers, counted in one pass over the text.
struct TextStatus: Equatable {
    var line = 1
    var column = 1
    var words = 0
    var characters = 0

    init(_ text: NSString, caret: Int) {
        let length = text.length
        let chunk = 16_384
        var buffer = [unichar](repeating: 0, count: chunk)
        var lineStart = 0
        var inWord = false
        var start = 0
        while start < length {
            let count = min(chunk, length - start)
            text.getCharacters(&buffer, range: NSRange(location: start, length: count))
            for i in 0..<count {
                let unit = buffer[i]
                if unit == 0x0A, start + i < caret {
                    line += 1
                    lineStart = start + i + 1
                }
                let isSpace = unit == 0x20 || (0x09...0x0D).contains(unit) || unit == 0xA0 || unit == 0x2028 || unit == 0x2029
                if !isSpace && !inWord { words += 1 }
                inWord = !isSpace
                // A surrogate pair is one character; so is a base plus its accent.
                if !(0xDC00...0xDFFF).contains(unit) && !(0x0300...0x036F).contains(unit) { characters += 1 }
            }
            start += count
        }
        column = min(caret, length) - lineStart + 1
    }
}
