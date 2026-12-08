import Foundation

// MARK: - JSON tools

enum JSONCheck {
    case valid
    case validJSON5
    case invalid(message: String, offset: Int?)
}

enum JSONTools {
    static func validate(_ s: String) -> JSONCheck {
        let data = Data(s.utf8)
        do {
            _ = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
            return .valid
        } catch {
            let ns = error as NSError
            let message = (ns.userInfo["NSDebugDescription"] as? String) ?? ns.localizedDescription
            if (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed, .json5Allowed])) != nil {
                return .validJSON5
            }
            return .invalid(message: message, offset: errorOffset(message: message, in: s))
        }
    }

    /// Converts "line X, column Y" or "character N" in a Foundation error message into a UTF-16 offset.
    private static func errorOffset(message: String, in s: String) -> Int? {
        let ns = s as NSString
        func ints(_ pattern: String) -> [Int]? {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let m = regex.firstMatch(in: message, range: NSRange(location: 0, length: (message as NSString).length))
            else { return nil }
            return (1..<m.numberOfRanges).compactMap { Int((message as NSString).substring(with: m.range(at: $0))) }
        }
        if let lc = ints(#"line (\d+), column (\d+)"#), lc.count == 2 {
            var line = 1, idx = 0
            while line < lc[0] && idx < ns.length {
                let r = ns.range(of: "\n", options: [], range: NSRange(location: idx, length: ns.length - idx))
                if r.location == NSNotFound { break }
                idx = r.location + 1
                line += 1
            }
            return min(idx + max(lc[1] - 1, 0), ns.length)
        }
        if let ch = ints(#"character (\d+)"#), let n = ch.first {
            // Foundation reports a UTF-8 byte offset; convert to UTF-16.
            let bytes = Array(s.utf8)
            let prefix = String(decoding: bytes.prefix(min(n, bytes.count)), as: UTF8.self)
            return min((prefix as NSString).length, ns.length)
        }
        return nil
    }

    static func format(_ s: String, indent: String) -> String { reflow(s, indent: indent, pretty: true) }
    static func minify(_ s: String) -> String { reflow(s, indent: "", pretty: false) }

    /// Token-level reformatter. Preserves key order and the exact text of strings/numbers
    /// (unlike JSONSerialization, which reorders keys). Tolerates comments and trailing commas.
    private static func reflow(_ s: String, indent: String, pretty: Bool) -> String {
        let c = Array(s.utf16)
        let n = c.count
        let ind = Array(indent.utf16)
        var out: [UInt16] = []
        out.reserveCapacity(n + n / 3)
        var level = 0
        var afterLineComment = false

        func newline() {
            out.append(0x0A)
            for _ in 0..<level { out.append(contentsOf: ind) }
        }
        func isWS(_ x: UInt16) -> Bool { x == 0x20 || x == 0x09 || x == 0x0A || x == 0x0D }

        var i = 0
        while i < n {
            let ch = c[i]
            switch ch {
            case 0x22, 0x27:   // " or ' (JSON5)
                let start = i
                i += 1
                while i < n {
                    if c[i] == 0x5C { i += 2; continue }
                    if c[i] == ch { i += 1; break }
                    i += 1
                }
                i = min(i, n)
                out.append(contentsOf: c[start..<i])
                afterLineComment = false
            case 0x7B, 0x5B:   // { [
                out.append(ch)
                var j = i + 1
                while j < n && isWS(c[j]) { j += 1 }
                let close: UInt16 = ch == 0x7B ? 0x7D : 0x5D
                if j < n && c[j] == close {
                    out.append(close)
                    i = j + 1
                } else {
                    level += 1
                    if pretty { newline() }
                    i += 1
                }
                afterLineComment = false
            case 0x7D, 0x5D:   // } ]
                level = max(0, level - 1)
                if pretty {
                    if !afterLineComment {
                        while let last = out.last, isWS(last) { out.removeLast() }
                    }
                    newline()
                }
                out.append(ch)
                i += 1
                afterLineComment = false
            case 0x2C:         // ,
                out.append(ch)
                if pretty { newline() }
                i += 1
                afterLineComment = false
            case 0x3A:         // :
                out.append(ch)
                if pretty { out.append(0x20) }
                i += 1
                afterLineComment = false
            case 0x20, 0x09, 0x0A, 0x0D:
                i += 1
            case 0x2F where i + 1 < n && (c[i + 1] == 0x2F || c[i + 1] == 0x2A):
                let start = i
                let isLine = c[i + 1] == 0x2F
                if isLine {
                    while i < n && c[i] != 0x0A { i += 1 }
                } else {
                    i += 2
                    while i + 1 < n && !(c[i] == 0x2A && c[i + 1] == 0x2F) { i += 1 }
                    i = min(i + 2, n)
                }
                if pretty {
                    if let last = out.last, !isWS(last) { out.append(0x20) }
                    out.append(contentsOf: c[start..<i])
                    if isLine { newline(); afterLineComment = true }
                }
            default:
                out.append(ch)
                i += 1
                afterLineComment = false
            }
        }
        while let last = out.last, isWS(last) { out.removeLast() }
        return String(decoding: out, as: UTF16.self)
    }
}
