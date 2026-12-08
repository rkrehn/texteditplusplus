import Foundation

struct LoadedFile {
    let text: String
    let encoding: String.Encoding
    let hasBOM: Bool
}

enum FileIO {
    static func read(_ url: URL) throws -> LoadedFile {
        let data = try Data(contentsOf: url)
        let head = [UInt8](data.prefix(4))
        if head.starts(with: [0xEF, 0xBB, 0xBF]) {
            return LoadedFile(text: String(decoding: data.dropFirst(3), as: UTF8.self), encoding: .utf8, hasBOM: true)
        }
        if head.starts(with: [0xFF, 0xFE]) || head.starts(with: [0xFE, 0xFF]),
           let s = String(data: data, encoding: .utf16) {
            return LoadedFile(text: s, encoding: .utf16, hasBOM: true)
        }
        if let s = String(data: data, encoding: .utf8) {
            return LoadedFile(text: s, encoding: .utf8, hasBOM: false)
        }
        if let s = String(data: data, encoding: .windowsCP1252) {
            return LoadedFile(text: s, encoding: .windowsCP1252, hasBOM: false)
        }
        return LoadedFile(text: String(decoding: data, as: UTF8.self), encoding: .utf8, hasBOM: false)
    }

    /// Writes the text and returns the encoding actually used (falls back to UTF-8
    /// if the text can no longer be represented in the original encoding).
    static func write(_ text: String, to url: URL, encoding: String.Encoding, hasBOM: Bool) throws -> String.Encoding {
        var enc = encoding
        var data: Data
        if let d = text.data(using: enc) {
            data = d
        } else {
            enc = .utf8
            data = Data(text.utf8)
        }
        if enc == .utf8 && hasBOM {
            data = Data([0xEF, 0xBB, 0xBF]) + data
        }
        try data.write(to: url.resolvingSymlinksInPath(), options: .atomic)
        return enc
    }

    static func name(of e: String.Encoding) -> String {
        switch e {
        case .utf8: return "UTF-8"
        case .utf16: return "UTF-16"
        case .windowsCP1252: return "Windows-1252"
        default: return String.localizedName(of: e)
        }
    }
}
