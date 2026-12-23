import Foundation

/// How a file on disk encodes its text, so saving writes back the same kind of
/// file. Decoding is only accepted when encoding the result reproduces the
/// original bytes: opening and saving an untouched file never changes it.
struct TextFileEncoding: Equatable {
    var encoding: String.Encoding
    var byteOrderMark = Data()

    static let utf8 = TextFileEncoding(encoding: .utf8)

    private static let marked: [TextFileEncoding] = [
        TextFileEncoding(encoding: .utf8, byteOrderMark: Data([0xEF, 0xBB, 0xBF])),
        TextFileEncoding(encoding: .utf16LittleEndian, byteOrderMark: Data([0xFF, 0xFE])),
        TextFileEncoding(encoding: .utf16BigEndian, byteOrderMark: Data([0xFE, 0xFF])),
    ]

    // Windows-1250 (Croatian and Central European) comes before Latin-1, which
    // accepts every byte and so guarantees a lossless result.
    private static let unmarked: [TextFileEncoding] = [
        .utf8,
        TextFileEncoding(encoding: .windowsCP1250),
        TextFileEncoding(encoding: .isoLatin1),
    ]

    static func decode(_ data: Data) -> (text: String, encoding: TextFileEncoding) {
        let candidates = marked.filter { data.starts(with: $0.byteOrderMark) } + unmarked
        for candidate in candidates {
            let body = Data(data.dropFirst(candidate.byteOrderMark.count))
            if let text = String(data: body, encoding: candidate.encoding),
               candidate.encode(text) == data {
                return (text, candidate)
            }
        }
        return (String(decoding: data, as: UTF8.self), .utf8)
    }

    /// Nil when the text has characters this encoding can't hold.
    func encode(_ text: String) -> Data? {
        text.data(using: encoding, allowLossyConversion: false).map { byteOrderMark + $0 }
    }
}
