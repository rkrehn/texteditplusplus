import AppKit

enum TokenKind {
    case key, string, number, literal, keyword, function, comment, punctuation, regex
    case type, tag, attribute, variable
    case bracket(Int)
    case heading, strong, emphasis, code, link, quote, listMarker
}

struct Token {
    let range: NSRange
    let kind: TokenKind
}

// MARK: - Language definitions for the generic code scanner

struct CodeSyntax {
    var keywords: Set<String> = []
    var literals: Set<String> = []
    var types: Set<String> = []
    var functionWords: Set<String> = []
    var caseInsensitive = false
    var lineComments: [[unichar]] = []
    var blockComment: ([unichar], [unichar])? = nil
    var quotes: Set<unichar> = [0x22, 0x27]
    var multilineQuotes: Set<unichar> = []
    var tripleQuotes = false
    var stringPrefixes: Set<String> = []        // lower-cased, e.g. python f"", rust r""
    var variablePrefixes: Set<unichar> = []     // $ (PHP, shell), @ (SQL)
    var identifierQuotes: Set<unichar> = []     // SQL "name" / `name`
    var decoratorPrefix: unichar? = nil         // @ (Python, Java, Swift)
    var regexLiterals = false
    var preprocessor = false                    // C-style #directives
    var shortSingleQuote = false                // Rust: 'a' char vs 'a lifetime
    var bangMacros = false                      // Rust: println!
    var csharpStrings = false                   // @"..." and $"..."
    var capitalizedAsType = false               // PascalCase → type, ALL_CAPS → constant

    static func u(_ s: String) -> [unichar] { Array(s.utf16) }
    static func words(_ s: String) -> Set<String> { Set(s.split(separator: " ").map(String.init)) }

    static let cComments: ([[unichar]], ([unichar], [unichar])) = ([CodeSyntax.u("//")], (CodeSyntax.u("/*"), CodeSyntax.u("*/")))

    static let javascript: CodeSyntax = {
        var s = CodeSyntax()
        s.keywords = CodeSyntax.words("break case catch class const continue debugger default delete do else export extends finally for function if import in instanceof let new return super switch throw try typeof var void while with yield async await of static from as interface enum implements private public protected readonly declare namespace abstract keyof type satisfies get set")
        s.literals = CodeSyntax.words("true false null undefined NaN Infinity this")
        s.lineComments = CodeSyntax.cComments.0
        s.blockComment = CodeSyntax.cComments.1
        s.quotes = [0x22, 0x27, 0x60]
        s.multilineQuotes = [0x60]
        s.regexLiterals = true
        s.capitalizedAsType = true
        return s
    }()

    static let php: CodeSyntax = {
        var s = CodeSyntax()
        s.keywords = CodeSyntax.words("abstract and array as break callable case catch class clone const continue declare default do echo else elseif empty enddeclare endfor endforeach endif endswitch endwhile enum extends final finally fn for foreach function global goto if implements include include_once instanceof insteadof interface isset list match namespace new or print private protected public readonly require require_once return static switch throw trait try unset use var while xor yield int string bool float void mixed object iterable never")
        s.literals = CodeSyntax.words("true false null self parent __class__ __dir__ __file__ __function__ __line__ __method__ __namespace__ __trait__ $this")
        s.caseInsensitive = true
        s.lineComments = [CodeSyntax.u("//"), CodeSyntax.u("#")]
        s.blockComment = CodeSyntax.cComments.1
        s.multilineQuotes = [0x22, 0x27]
        s.variablePrefixes = [0x24]
        s.capitalizedAsType = true
        return s
    }()

    static let python: CodeSyntax = {
        var s = CodeSyntax()
        s.keywords = CodeSyntax.words("and as assert async await break class continue def del elif else except finally for from global if import in is lambda nonlocal not or pass raise return try while with yield match case")
        s.literals = CodeSyntax.words("True False None self cls")
        s.functionWords = CodeSyntax.words("print len range open isinstance super enumerate zip map filter sorted int str float list dict set tuple bool type")
        s.lineComments = [CodeSyntax.u("#")]
        s.tripleQuotes = true
        s.stringPrefixes = CodeSyntax.words("r u b f br rb fr rf")
        s.decoratorPrefix = 0x40
        s.capitalizedAsType = true
        return s
    }()

    static let shell: CodeSyntax = {
        var s = CodeSyntax()
        s.keywords = CodeSyntax.words("if then else elif fi for while until do done case esac in function select return break continue exit local export readonly declare typeset unset shift source alias set trap eval exec time")
        s.functionWords = CodeSyntax.words("echo printf cd pwd read test cat grep egrep sed awk ls mkdir rmdir rm cp mv ln chmod chown curl wget sudo git npm npx yarn pnpm node python python3 pip pip3 docker kubectl brew make kill sleep find xargs sort uniq head tail tr cut wc tee touch tar zip unzip ssh scp open which env")
        s.literals = CodeSyntax.words("true false")
        s.lineComments = [CodeSyntax.u("#")]
        s.quotes = [0x22, 0x27, 0x60]
        s.multilineQuotes = [0x22, 0x27, 0x60]
        s.variablePrefixes = [0x24]
        return s
    }()

    static let sql: CodeSyntax = {
        var s = CodeSyntax()
        s.keywords = CodeSyntax.words("select from where and or not in is like between exists as on join inner left right full outer cross apply union all distinct top limit offset fetch next rows only order by group having insert into values update set delete merge using matched create alter drop truncate table view index unique primary key foreign references constraint default check database schema procedure proc function trigger returns return begin end declare if else while case when then exec execute go with as nolock asc desc identity auto_increment cascade grant revoke commit rollback transaction tran over partition rank row_number dense_rank lag lead coalesce isnull nullif cast convert int integer bigint smallint tinyint bit decimal numeric float real money date datetime datetime2 datetimeoffset time timestamp char varchar nchar nvarchar text ntext uniqueidentifier varbinary binary boolean serial json jsonb uuid output print raiserror throw try catch")
        s.literals = CodeSyntax.words("null true false")
        s.caseInsensitive = true
        s.lineComments = [CodeSyntax.u("--")]
        s.blockComment = CodeSyntax.cComments.1
        s.quotes = [0x27]
        s.multilineQuotes = [0x27]
        s.identifierQuotes = [0x22, 0x60]
        s.variablePrefixes = [0x40]
        return s
    }()

    static let csharp: CodeSyntax = {
        var s = CodeSyntax()
        s.keywords = CodeSyntax.words("abstract as async await base bool break byte case catch char checked class const continue decimal default delegate do double else enum event explicit extern finally fixed float for foreach get goto if implicit in init int interface internal is lock long namespace new nint nuint object operator out override params partial private protected public readonly record ref required return sbyte sealed set short sizeof stackalloc static string struct switch throw try typeof uint ulong unchecked unsafe ushort using var virtual void volatile when where while with yield dynamic nameof global value")
        s.literals = CodeSyntax.words("true false null this")
        s.lineComments = CodeSyntax.cComments.0
        s.blockComment = CodeSyntax.cComments.1
        s.csharpStrings = true
        s.preprocessor = true
        s.capitalizedAsType = true
        return s
    }()

    static let java: CodeSyntax = {
        var s = CodeSyntax()
        s.keywords = CodeSyntax.words("abstract assert boolean break byte case catch char class const continue default do double else enum extends final finally float for goto if implements import instanceof int interface long native new package private protected public record return sealed short static strictfp super switch synchronized throw throws transient try var void volatile while yield fun val when object companion override open data internal lateinit by is")
        s.literals = CodeSyntax.words("true false null this")
        s.lineComments = CodeSyntax.cComments.0
        s.blockComment = CodeSyntax.cComments.1
        s.tripleQuotes = true
        s.decoratorPrefix = 0x40
        s.capitalizedAsType = true
        return s
    }()

    static let cpp: CodeSyntax = {
        var s = CodeSyntax()
        s.keywords = CodeSyntax.words("auto break case catch char class const constexpr continue default delete do double else enum explicit extern float for friend goto if inline int long mutable namespace new noexcept operator private protected public register return short signed sizeof static static_cast dynamic_cast reinterpret_cast const_cast struct switch template throw try typedef typename union unsigned using virtual void volatile while bool override final size_t uint8_t uint16_t uint32_t uint64_t int8_t int16_t int32_t int64_t @interface @implementation @end @property id")
        s.literals = CodeSyntax.words("true false NULL nullptr this nil YES NO self")
        s.lineComments = CodeSyntax.cComments.0
        s.blockComment = CodeSyntax.cComments.1
        s.preprocessor = true
        s.capitalizedAsType = true
        return s
    }()

    static let go: CodeSyntax = {
        var s = CodeSyntax()
        s.keywords = CodeSyntax.words("break case chan const continue default defer else fallthrough for func go goto if import interface map package range return select struct switch type var")
        s.types = CodeSyntax.words("bool byte complex64 complex128 error float32 float64 int int8 int16 int32 int64 rune string uint uint8 uint16 uint32 uint64 uintptr any")
        s.functionWords = CodeSyntax.words("append cap close copy delete len make new panic print println recover")
        s.literals = CodeSyntax.words("true false nil iota")
        s.lineComments = CodeSyntax.cComments.0
        s.blockComment = CodeSyntax.cComments.1
        s.quotes = [0x22, 0x27, 0x60]
        s.multilineQuotes = [0x60]
        s.capitalizedAsType = true
        return s
    }()

    static let rust: CodeSyntax = {
        var s = CodeSyntax()
        s.keywords = CodeSyntax.words("as async await break const continue crate dyn else enum extern fn for if impl in let loop match mod move mut pub ref return static struct super trait type unsafe use where while")
        s.types = CodeSyntax.words("i8 i16 i32 i64 i128 isize u8 u16 u32 u64 u128 usize f32 f64 bool char str")
        s.literals = CodeSyntax.words("true false self Self")
        s.lineComments = CodeSyntax.cComments.0
        s.blockComment = CodeSyntax.cComments.1
        s.multilineQuotes = [0x22]
        s.stringPrefixes = CodeSyntax.words("r b br")
        s.shortSingleQuote = true
        s.bangMacros = true
        s.capitalizedAsType = true
        return s
    }()

    static let swift: CodeSyntax = {
        var s = CodeSyntax()
        s.keywords = CodeSyntax.words("actor any associatedtype async await break case catch class continue default defer deinit do else enum extension fallthrough fileprivate final for func guard if import in indirect infix init inout internal is lazy let mutating nonisolated open operator override postfix precedencegroup prefix private protocol public repeat required rethrows return some static struct subscript switch throw throws try typealias unowned var weak where while get set willSet didSet convenience dynamic optional")
        s.literals = CodeSyntax.words("true false nil self Self super")
        s.lineComments = CodeSyntax.cComments.0
        s.blockComment = CodeSyntax.cComments.1
        s.quotes = [0x22]
        s.tripleQuotes = true
        s.decoratorPrefix = 0x40
        s.capitalizedAsType = true
        return s
    }()

    static func forLanguage(_ language: Language) -> CodeSyntax? {
        switch language {
        case .javascript: return javascript
        case .php: return php
        case .python: return python
        case .shell: return shell
        case .sql: return sql
        case .csharp: return csharp
        case .java: return java
        case .cpp: return cpp
        case .go: return go
        case .rust: return rust
        case .swift: return swift
        default: return nil
        }
    }
}

// MARK: - Highlighter

enum SyntaxHighlighter {
    /// Documents larger than this (UTF-16 units) are shown without highlighting.
    static let maxLength = 5_000_000

    static func tokens(in text: NSString, language: Language) -> [Token] {
        switch language {
        case .plain: return []
        case .markdown: return regexTokens(text, markdownRules)
        case .yaml: return regexTokens(text, yamlRules)
        case .config: return regexTokens(text, configRules)
        default: break
        }
        let n = text.length
        var buf = [unichar](repeating: 0, count: n)
        if n > 0 { text.getCharacters(&buf, range: NSRange(location: 0, length: n)) }
        var out: [Token] = []
        out.reserveCapacity(n / 6)
        switch language {
        case .json: jsonTokens(buf, into: &out)
        case .html: markupTokens(buf, 0, n, html: true, php: false, into: &out)
        case .xml: markupTokens(buf, 0, n, html: false, php: false, into: &out)
        case .php: markupTokens(buf, 0, n, html: true, php: true, into: &out)
        case .css: cssTokens(buf, 0, n, into: &out)
        default:
            if let syntax = CodeSyntax.forLanguage(language) { codeTokens(buf, 0, n, syntax, into: &out) }
        }
        return out
    }

    static func font(for kind: TokenKind, base: NSFont) -> NSFont? {
        switch kind {
        case .heading, .strong, .listMarker:
            return NSFont.monospacedSystemFont(ofSize: base.pointSize, weight: .bold)
        case .emphasis, .quote:
            return NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask)
        case .code:
            return base
        default:
            return nil
        }
    }

    // MARK: Character helpers

    @inline(__always) private static func isSpace(_ c: unichar) -> Bool {
        c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D
    }
    @inline(__always) private static func isDigit(_ c: unichar) -> Bool { c >= 0x30 && c <= 0x39 }
    @inline(__always) private static func isHex(_ c: unichar) -> Bool {
        isDigit(c) || (c >= 0x41 && c <= 0x46) || (c >= 0x61 && c <= 0x66)
    }
    @inline(__always) private static func isUpper(_ c: unichar) -> Bool { c >= 0x41 && c <= 0x5A }
    @inline(__always) private static func isIdentStart(_ c: unichar) -> Bool {
        (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F || c == 0x24 || c > 0x7F
    }
    @inline(__always) private static func isIdentPart(_ c: unichar) -> Bool { isIdentStart(c) || isDigit(c) }
    @inline(__always) private static func range(_ start: Int, _ end: Int) -> NSRange {
        NSRange(location: start, length: end - start)
    }
    private static func word(_ c: [unichar], _ s: Int, _ e: Int) -> String {
        String(decoding: c[s..<e], as: UTF16.self)
    }

    private static func matchAt(_ c: [unichar], _ i: Int, _ p: [unichar], _ limit: Int) -> Bool {
        guard i + p.count <= limit else { return false }
        for k in 0..<p.count where c[i + k] != p[k] { return false }
        return true
    }

    /// Case-insensitive match; `p` must be lower-case ASCII.
    private static func matchAtCI(_ c: [unichar], _ i: Int, _ p: [unichar], _ limit: Int) -> Bool {
        guard i + p.count <= limit else { return false }
        for k in 0..<p.count {
            var x = c[i + k]
            if x >= 0x41 && x <= 0x5A { x += 32 }
            if x != p[k] { return false }
        }
        return true
    }

    /// Returns the index just past the closing quote (or end of line / limit if unterminated).
    private static func scanString(_ c: [unichar], from start: Int, quote: unichar, multiline: Bool, limit: Int) -> Int {
        var i = start + 1
        while i < limit {
            let d = c[i]
            if d == 0x5C { i += 2; continue }
            if d == quote { return i + 1 }
            if d == 0x0A && !multiline { return i }
            i += 1
        }
        return limit
    }

    // MARK: JSON

    private static let jsonLiterals: Set<String> = ["true", "false", "null", "NaN", "Infinity"]

    private static func jsonTokens(_ c: [unichar], into out: inout [Token]) {
        let n = c.count
        var i = 0
        var depth = 0
        while i < n {
            let ch = c[i]
            if ch == 0x22 {
                let start = i
                i = scanString(c, from: i, quote: 0x22, multiline: false, limit: n)
                var j = i
                while j < n && isSpace(c[j]) { j += 1 }
                let isKey = j < n && c[j] == 0x3A
                out.append(Token(range: range(start, i), kind: isKey ? .key : .string))
            } else if ch == 0x2D || isDigit(ch) {
                let start = i
                i += 1
                while i < n {
                    let d = c[i]
                    if isDigit(d) || d == 0x2E || d == 0x65 || d == 0x45 || d == 0x2B || d == 0x2D { i += 1 } else { break }
                }
                out.append(Token(range: range(start, i), kind: .number))
            } else if ch == 0x7B || ch == 0x5B {
                out.append(Token(range: range(i, i + 1), kind: .bracket(depth)))
                depth += 1
                i += 1
            } else if ch == 0x7D || ch == 0x5D {
                depth = max(0, depth - 1)
                out.append(Token(range: range(i, i + 1), kind: .bracket(depth)))
                i += 1
            } else if ch == 0x3A || ch == 0x2C {
                out.append(Token(range: range(i, i + 1), kind: .punctuation))
                i += 1
            } else if ch == 0x2F, i + 1 < n, (c[i + 1] == 0x2F || c[i + 1] == 0x2A) {
                let start = i
                if c[i + 1] == 0x2F {
                    while i < n && c[i] != 0x0A { i += 1 }
                } else {
                    i += 2
                    while i + 1 < n && !(c[i] == 0x2A && c[i + 1] == 0x2F) { i += 1 }
                    i = min(i + 2, n)
                }
                out.append(Token(range: range(start, i), kind: .comment))
            } else if isIdentStart(ch) {
                let start = i
                while i < n && isIdentPart(c[i]) { i += 1 }
                if jsonLiterals.contains(word(c, start, i)) {
                    out.append(Token(range: range(start, i), kind: .literal))
                }
            } else {
                i += 1
            }
        }
    }

    // MARK: Generic code scanner (JS, PHP, Python, Shell, SQL, C#, Java, C/C++, Go, Rust, Swift)

    private static func codeTokens(_ c: [unichar], _ from: Int, _ to: Int, _ syn: CodeSyntax, into out: inout [Token]) {
        var i = from
        var depth = 0
        var regexAllowed = true
        var atLineStart = true

        while i < to {
            let ch = c[i]
            if ch == 0x0A { atLineStart = true; i += 1; continue }
            if isSpace(ch) { i += 1; continue }
            let start = i
            let lineStart = atLineStart
            atLineStart = false

            // Block comment
            if let block = syn.blockComment, matchAt(c, i, block.0, to) {
                i += block.0.count
                while i < to && !matchAt(c, i, block.1, to) { i += 1 }
                i = min(i + block.1.count, to)
                out.append(Token(range: range(start, i), kind: .comment))
                continue
            }
            // Line comment (but not shell's $# or ${#var})
            if syn.lineComments.contains(where: { matchAt(c, i, $0, to) })
                && !(ch == 0x23 && i > from && (c[i - 1] == 0x24 || c[i - 1] == 0x7B)) {
                while i < to && c[i] != 0x0A { i += 1 }
                out.append(Token(range: range(start, i), kind: .comment))
                continue
            }
            // C preprocessor directive
            if syn.preprocessor && ch == 0x23 && lineStart {
                i += 1
                while i < to && (c[i] == 0x20 || c[i] == 0x09) { i += 1 }
                let wordStart = i
                while i < to && isIdentPart(c[i]) { i += 1 }
                out.append(Token(range: range(start, i), kind: .keyword))
                let directive = word(c, wordStart, i)
                if directive == "include" || directive == "import" {
                    while i < to && (c[i] == 0x20 || c[i] == 0x09) { i += 1 }
                    if i < to && c[i] == 0x3C {
                        let s = i
                        while i < to && c[i] != 0x3E && c[i] != 0x0A { i += 1 }
                        i = min(i + 1, to)
                        out.append(Token(range: range(s, i), kind: .string))
                    }
                }
                continue
            }
            // C# verbatim / interpolated strings: @"..." $"..." $@"..." @$"..."
            if syn.csharpStrings && (ch == 0x40 || ch == 0x24) {
                var j = i
                var verbatim = false
                while j < to && j - i < 3 && (c[j] == 0x40 || c[j] == 0x24) {
                    if c[j] == 0x40 { verbatim = true }
                    j += 1
                }
                if j < to && c[j] == 0x22 {
                    i = verbatim ? scanVerbatim(c, from: j, limit: to) : scanString(c, from: j, quote: 0x22, multiline: false, limit: to)
                    out.append(Token(range: range(start, i), kind: .string))
                    regexAllowed = false
                    continue
                }
            }
            // Strings
            if syn.quotes.contains(ch) {
                if syn.tripleQuotes && matchAt(c, i, [ch, ch, ch], to) {
                    i = scanTriple(c, from: i, quote: ch, limit: to)
                } else if ch == 0x27 && syn.shortSingleQuote {
                    // Rust: 'x' or '\n' / '\u{..}' is a char literal; 'a (no closing quote) is a lifetime.
                    if i + 2 < to && c[i + 1] != 0x5C && c[i + 2] == 0x27 {
                        i += 3
                    } else if i + 1 < to && c[i + 1] == 0x5C {
                        let end = scanString(c, from: i, quote: 0x27, multiline: false, limit: to)
                        guard end - i <= 12, c[end - 1] == 0x27 else { i += 1; continue }
                        i = end
                    } else {
                        i += 1
                        continue
                    }
                } else {
                    i = scanString(c, from: i, quote: ch, multiline: syn.multilineQuotes.contains(ch), limit: to)
                }
                out.append(Token(range: range(start, i), kind: .string))
                regexAllowed = false
                continue
            }
            if syn.identifierQuotes.contains(ch) {
                i = scanString(c, from: i, quote: ch, multiline: false, limit: to)
                out.append(Token(range: range(start, i), kind: .variable))
                regexAllowed = false
                continue
            }
            // Variables: $name, ${name}, $1, @name
            if syn.variablePrefixes.contains(ch), i + 1 < to,
               isIdentStart(c[i + 1]) || c[i + 1] == 0x7B || isDigit(c[i + 1]) || (ch == 0x24 && (c[i + 1] == 0x40 || c[i + 1] == 0x23 || c[i + 1] == 0x3F)) {
                if c[i + 1] == 0x7B {
                    i += 2
                    while i < to && c[i] != 0x7D && c[i] != 0x0A { i += 1 }
                    i = min(i + 1, to)
                } else if !isIdentStart(c[i + 1]) && !isDigit(c[i + 1]) {
                    i += 2               // $@ $# $?
                } else {
                    i += 1
                    while i < to && isIdentPart(c[i]) && c[i] != 0x24 { i += 1 }
                }
                out.append(Token(range: range(start, i), kind: .variable))
                regexAllowed = false
                continue
            }
            // Decorators / annotations
            if let d = syn.decoratorPrefix, ch == d, i + 1 < to, isIdentStart(c[i + 1]) {
                i += 1
                while i < to && (isIdentPart(c[i]) || c[i] == 0x2E) { i += 1 }
                out.append(Token(range: range(start, i), kind: .function))
                continue
            }
            // Numbers
            if isDigit(ch) || (ch == 0x2E && i + 1 < to && isDigit(c[i + 1])) {
                let isHexNum = ch == 0x30 && i + 1 < to && (c[i + 1] == 0x78 || c[i + 1] == 0x58)
                i += 1
                while i < to {
                    let d = c[i]
                    if isIdentPart(d) && d != 0x24 || d == 0x2E {
                        i += 1
                    } else if (d == 0x2B || d == 0x2D) && !isHexNum && (c[i - 1] == 0x65 || c[i - 1] == 0x45) {
                        i += 1
                    } else {
                        break
                    }
                }
                out.append(Token(range: range(start, i), kind: .number))
                regexAllowed = false
                continue
            }
            // Identifiers
            if isIdentStart(ch) {
                i += 1
                while i < to && isIdentPart(c[i]) && !(c[i] == 0x24 && syn.variablePrefixes.contains(0x24)) { i += 1 }
                let w = word(c, start, i)
                let key = syn.caseInsensitive ? w.lowercased() : w

                // Prefixed strings: f"..." r'...' b"..."
                if i < to, syn.quotes.contains(c[i]), !syn.stringPrefixes.isEmpty, syn.stringPrefixes.contains(w.lowercased()) {
                    let q = c[i]
                    if syn.tripleQuotes && matchAt(c, i, [q, q, q], to) {
                        i = scanTriple(c, from: i, quote: q, limit: to)
                    } else {
                        i = scanString(c, from: i, quote: q, multiline: syn.multilineQuotes.contains(q), limit: to)
                    }
                    out.append(Token(range: range(start, i), kind: .string))
                    regexAllowed = false
                    continue
                }

                var kind: TokenKind? = nil
                if syn.literals.contains(key) {
                    kind = .literal
                    regexAllowed = false
                } else if syn.keywords.contains(key) {
                    kind = .keyword
                    regexAllowed = true
                } else {
                    regexAllowed = false
                    var j = i
                    while j < to && (c[j] == 0x20 || c[j] == 0x09) { j += 1 }
                    if syn.bangMacros && i < to && c[i] == 0x21 {
                        i += 1
                        kind = .function
                    } else if syn.types.contains(key) {
                        kind = .type
                    } else if j < to && c[j] == 0x28 {
                        kind = isUpper(ch) && syn.capitalizedAsType ? .type : .function
                    } else if syn.functionWords.contains(key) {
                        kind = .function
                    } else if syn.capitalizedAsType && isUpper(ch) {
                        let allCaps = w.count > 1 && w.unicodeScalars.allSatisfy {
                            ($0.value >= 0x41 && $0.value <= 0x5A) || ($0.value >= 0x30 && $0.value <= 0x39) || $0.value == 0x5F
                        }
                        kind = allCaps ? .literal : .type
                    }
                }
                if let kind = kind { out.append(Token(range: range(start, i), kind: kind)) }
                continue
            }
            // Regex literals (JavaScript)
            if syn.regexLiterals && ch == 0x2F && regexAllowed, let end = scanRegex(c, from: i, limit: to) {
                i = end
                out.append(Token(range: range(start, i), kind: .regex))
                regexAllowed = false
                continue
            }
            // Brackets and operators
            switch ch {
            case 0x28, 0x5B, 0x7B:
                out.append(Token(range: range(i, i + 1), kind: .bracket(depth)))
                depth += 1
                regexAllowed = true
            case 0x29, 0x5D, 0x7D:
                depth = max(0, depth - 1)
                out.append(Token(range: range(i, i + 1), kind: .bracket(depth)))
                regexAllowed = (ch == 0x7D)
            default:
                regexAllowed = true
            }
            i += 1
        }
    }

    private static func scanTriple(_ c: [unichar], from start: Int, quote q: unichar, limit: Int) -> Int {
        var i = start + 3
        while i < limit {
            if c[i] == 0x5C { i += 2; continue }
            if matchAt(c, i, [q, q, q], limit) { return i + 3 }
            i += 1
        }
        return limit
    }

    /// C# verbatim string: no backslash escapes, "" is an escaped quote.
    private static func scanVerbatim(_ c: [unichar], from quoteIndex: Int, limit: Int) -> Int {
        var i = quoteIndex + 1
        while i < limit {
            if c[i] == 0x22 {
                if i + 1 < limit && c[i + 1] == 0x22 { i += 2; continue }
                return i + 1
            }
            i += 1
        }
        return limit
    }

    private static func scanRegex(_ c: [unichar], from start: Int, limit: Int) -> Int? {
        var i = start + 1
        var inClass = false
        while i < limit {
            let d = c[i]
            if d == 0x5C { i += 2; continue }
            if d == 0x0A { return nil }
            if d == 0x5B {
                inClass = true
            } else if d == 0x5D {
                inClass = false
            } else if d == 0x2F && !inClass {
                i += 1
                while i < limit && isIdentPart(c[i]) { i += 1 }
                return i
            }
            i += 1
        }
        return nil
    }

    // MARK: HTML / XML / PHP

    private static let commentOpen = CodeSyntax.u("<!--"), commentClose = CodeSyntax.u("-->")
    private static let cdataOpen = CodeSyntax.u("<![CDATA["), cdataClose = CodeSyntax.u("]]>")
    private static let xmlDecl = CodeSyntax.u("<?xml"), phpWord = CodeSyntax.u("php")
    private static let scriptClose = CodeSyntax.u("</script"), styleClose = CodeSyntax.u("</style")

    private static func markupTokens(_ c: [unichar], _ from: Int, _ to: Int, html: Bool, php: Bool, into out: inout [Token]) {
        var i = from
        while i < to {
            let ch = c[i]

            // <?php ... ?>  /  <?= ... ?>
            if php && ch == 0x3C && i + 1 < to && c[i + 1] == 0x3F && !matchAtCI(c, i, xmlDecl, to) {
                let start = i
                var j = i + 2
                if matchAtCI(c, j, phpWord, to) { j += 3 } else if j < to && c[j] == 0x3D { j += 1 }
                out.append(Token(range: range(start, j), kind: .tag))
                var k = j
                while k + 1 < to && !(c[k] == 0x3F && c[k + 1] == 0x3E) { k += 1 }
                let codeEnd = k + 1 < to ? k : to
                codeTokens(c, j, codeEnd, CodeSyntax.php, into: &out)
                if codeEnd < to {
                    out.append(Token(range: range(codeEnd, codeEnd + 2), kind: .tag))
                    i = codeEnd + 2
                } else {
                    i = to
                }
                continue
            }

            if ch == 0x3C {
                if matchAt(c, i, commentOpen, to) {
                    let start = i
                    i += commentOpen.count
                    while i < to && !matchAt(c, i, commentClose, to) { i += 1 }
                    i = min(i + commentClose.count, to)
                    out.append(Token(range: range(start, i), kind: .comment))
                    continue
                }
                if matchAt(c, i, cdataOpen, to) {
                    let start = i
                    i += cdataOpen.count
                    while i < to && !matchAt(c, i, cdataClose, to) { i += 1 }
                    i = min(i + cdataClose.count, to)
                    out.append(Token(range: range(start, i), kind: .string))
                    continue
                }
                if i + 1 < to, isIdentStart(c[i + 1]) || c[i + 1] == 0x2F || c[i + 1] == 0x21 || c[i + 1] == 0x3F {
                    let start = i
                    i += 1
                    var closing = false
                    if c[i] == 0x2F || c[i] == 0x21 || c[i] == 0x3F {
                        closing = c[i] == 0x2F
                        i += 1
                    }
                    out.append(Token(range: range(start, i), kind: .punctuation))
                    let nameStart = i
                    while i < to && (isIdentPart(c[i]) || c[i] == 0x2D || c[i] == 0x3A || c[i] == 0x2E) { i += 1 }
                    let name = word(c, nameStart, i).lowercased()
                    if i > nameStart { out.append(Token(range: range(nameStart, i), kind: .tag)) }

                    // Attributes
                    var afterEquals = false
                    while i < to {
                        let d = c[i]
                        if d == 0x3E {
                            out.append(Token(range: range(i, i + 1), kind: .punctuation))
                            i += 1
                            break
                        }
                        if (d == 0x2F || d == 0x3F) && i + 1 < to && c[i + 1] == 0x3E {
                            out.append(Token(range: range(i, i + 2), kind: .punctuation))
                            i += 2
                            break
                        }
                        if d == 0x3C { break }   // malformed tag or embedded <?php
                        if isSpace(d) { i += 1; continue }
                        if d == 0x3D {
                            out.append(Token(range: range(i, i + 1), kind: .punctuation))
                            afterEquals = true
                            i += 1
                            continue
                        }
                        let s = i
                        if d == 0x22 || d == 0x27 {
                            i = scanString(c, from: i, quote: d, multiline: true, limit: to)
                            out.append(Token(range: range(s, i), kind: .string))
                        } else {
                            while i < to && !isSpace(c[i]) && c[i] != 0x3D && c[i] != 0x3E && c[i] != 0x3C
                                    && !(c[i] == 0x2F && i + 1 < to && c[i + 1] == 0x3E) { i += 1 }
                            if i == s { i += 1; continue }
                            out.append(Token(range: range(s, i), kind: afterEquals ? .string : .attribute))
                        }
                        afterEquals = false
                    }

                    // Embedded <script> and <style> content
                    if html && !closing && (name == "script" || name == "style") {
                        let closeTag = name == "script" ? scriptClose : styleClose
                        var k = i
                        while k < to && !matchAtCI(c, k, closeTag, to) { k += 1 }
                        if name == "script" {
                            codeTokens(c, i, k, CodeSyntax.javascript, into: &out)
                        } else {
                            cssTokens(c, i, k, into: &out)
                        }
                        i = k
                    }
                    continue
                }
            }
            // Entities: &amp; &#123;
            if ch == 0x26 {
                var j = i + 1
                while j < to && j - i < 12 && (isIdentPart(c[j]) || c[j] == 0x23) { j += 1 }
                if j < to && c[j] == 0x3B && j > i + 1 {
                    out.append(Token(range: range(i, j + 1), kind: .number))
                    i = j + 1
                    continue
                }
            }
            i += 1
        }
    }

    // MARK: CSS / SCSS / LESS

    private static func cssTokens(_ c: [unichar], _ from: Int, _ to: Int, into out: inout [Token]) {
        var i = from
        var depth = 0
        var inValue = false
        while i < to {
            let ch = c[i]
            if isSpace(ch) { i += 1; continue }
            let start = i

            if ch == 0x2F && i + 1 < to && c[i + 1] == 0x2A {
                i += 2
                while i + 1 < to && !(c[i] == 0x2A && c[i + 1] == 0x2F) { i += 1 }
                i = min(i + 2, to)
                out.append(Token(range: range(start, i), kind: .comment))
                continue
            }
            if ch == 0x2F && i + 1 < to && c[i + 1] == 0x2F && !inValue {
                while i < to && c[i] != 0x0A { i += 1 }
                out.append(Token(range: range(start, i), kind: .comment))
                continue
            }
            if ch == 0x22 || ch == 0x27 {
                i = scanString(c, from: i, quote: ch, multiline: false, limit: to)
                out.append(Token(range: range(start, i), kind: .string))
                continue
            }
            if ch == 0x7B {
                out.append(Token(range: range(i, i + 1), kind: .bracket(depth)))
                depth += 1
                inValue = false
                i += 1
                continue
            }
            if ch == 0x7D {
                depth = max(0, depth - 1)
                out.append(Token(range: range(i, i + 1), kind: .bracket(depth)))
                inValue = false
                i += 1
                continue
            }
            if ch == 0x3B {
                inValue = false
                i += 1
                continue
            }
            if ch == 0x40 {   // @media, @import, @mixin, @include
                i += 1
                while i < to && (isIdentPart(c[i]) || c[i] == 0x2D) { i += 1 }
                out.append(Token(range: range(start, i), kind: .keyword))
                continue
            }
            if ch == 0x24, i + 1 < to, isIdentStart(c[i + 1]) {   // SCSS $variable
                i += 1
                while i < to && (isIdentPart(c[i]) || c[i] == 0x2D) && c[i] != 0x24 { i += 1 }
                out.append(Token(range: range(start, i), kind: .variable))
                continue
            }
            if ch == 0x24 {   // lone $ — skip so identifier loops below always advance
                i += 1
                continue
            }
            if ch == 0x21 {   // !important
                var j = i + 1
                while j < to && isIdentPart(c[j]) { j += 1 }
                if j > i + 1 {
                    out.append(Token(range: range(i, j), kind: .keyword))
                    i = j
                    continue
                }
            }

            if inValue {
                if isDigit(ch) || ((ch == 0x2E || ch == 0x2D || ch == 0x2B) && i + 1 < to && isDigit(c[i + 1])) {
                    i += 1
                    while i < to && (isDigit(c[i]) || c[i] == 0x2E) { i += 1 }
                    while i < to && ((isIdentStart(c[i]) && c[i] != 0x24) || c[i] == 0x25) { i += 1 }   // units, %
                    out.append(Token(range: range(start, i), kind: .number))
                    continue
                }
                if ch == 0x23 {   // #hex color
                    i += 1
                    while i < to && isHex(c[i]) { i += 1 }
                    out.append(Token(range: range(start, i), kind: .number))
                    continue
                }
                if isIdentStart(ch) || ch == 0x2D {
                    while i < to && (isIdentPart(c[i]) || c[i] == 0x2D) && c[i] != 0x24 { i += 1 }
                    let isCall = i < to && c[i] == 0x28
                    out.append(Token(range: range(start, i), kind: isCall ? .function : .literal))
                    continue
                }
                i += 1
                continue
            }

            // Property name: `ident:` where the declaration ends in ; or } (not a nested selector's {)
            if (isIdentStart(ch) || ch == 0x2D) && depth > 0 {
                var j = i
                while j < to && (isIdentPart(c[j]) || c[j] == 0x2D) && c[j] != 0x24 { j += 1 }
                var k = j
                while k < to && (c[k] == 0x20 || c[k] == 0x09) { k += 1 }
                if k < to && c[k] == 0x3A {
                    var m = k + 1
                    while m < to && c[m] != 0x3B && c[m] != 0x7B && c[m] != 0x7D { m += 1 }
                    if m >= to || c[m] != 0x7B {
                        out.append(Token(range: range(i, j), kind: .attribute))
                        out.append(Token(range: range(k, k + 1), kind: .punctuation))
                        i = k + 1
                        inValue = true
                        continue
                    }
                }
            }

            // Selectors
            if ch == 0x2E || ch == 0x23 || ch == 0x3A {   // .class  #id  :pseudo
                i += 1
                if ch == 0x3A && i < to && c[i] == 0x3A { i += 1 }
                while i < to && (isIdentPart(c[i]) || c[i] == 0x2D) && c[i] != 0x24 { i += 1 }
                out.append(Token(range: range(start, i), kind: ch == 0x3A ? .keyword : .function))
                continue
            }
            if isIdentStart(ch) {
                while i < to && (isIdentPart(c[i]) || c[i] == 0x2D) && c[i] != 0x24 { i += 1 }
                out.append(Token(range: range(start, i), kind: .tag))
                continue
            }
            if ch == 0x5B || ch == 0x5D || ch == 0x28 || ch == 0x29 || ch == 0x2C || ch == 0x3E || ch == 0x2B || ch == 0x7E || ch == 0x26 || ch == 0x2A {
                out.append(Token(range: range(i, i + 1), kind: .punctuation))
            }
            i += 1
        }
    }

    // MARK: Regex-rule languages (Markdown, YAML, config)

    typealias Rule = (NSRegularExpression, Int, TokenKind)

    private static func rule(_ pattern: String, _ group: Int = 0, _ kind: TokenKind) -> Rule {
        // Patterns are constant and known-good.
        (try! NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]), group, kind)
    }

    private static func regexTokens(_ text: NSString, _ rules: [Rule]) -> [Token] {
        let s = text as String
        let full = NSRange(location: 0, length: text.length)
        var out: [Token] = []
        for (regex, group, kind) in rules {
            for m in regex.matches(in: s, options: [], range: full) {
                let r = m.range(at: group)
                if r.location != NSNotFound && r.length > 0 { out.append(Token(range: r, kind: kind)) }
            }
        }
        return out
    }

    private static let markdownRules: [Rule] = [
        SyntaxHighlighter.rule(#"^ {0,3}#{1,6}(?:[ \t].*)?$"#, 0, .heading),
        SyntaxHighlighter.rule(#"^ {0,3}>.*$"#, 0, .quote),
        SyntaxHighlighter.rule(#"^[ \t]*(?:[-*+]|\d{1,9}[.)])(?=[ \t])"#, 0, .listMarker),
        SyntaxHighlighter.rule(#"^ {0,3}(?:(?:-[ \t]*){3,}|(?:\*[ \t]*){3,}|(?:_[ \t]*){3,})$"#, 0, .punctuation),
        SyntaxHighlighter.rule(#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#, 0, .strong),
        SyntaxHighlighter.rule(#"(?<![*_\w])([*_])(?=[^\s*_])([^*_\n]+?)(?<=[^\s*_])\1(?![*_\w])"#, 0, .emphasis),
        SyntaxHighlighter.rule(#"~~(?=\S).+?(?<=\S)~~"#, 0, .quote),
        SyntaxHighlighter.rule(#"!?\[[^\]\n]*\]\([^)\n]*\)"#, 0, .link),
        SyntaxHighlighter.rule(#"<https?://[^>\s]+>|(?<![(<])\bhttps?://[^\s)>\]]+"#, 0, .link),
        SyntaxHighlighter.rule(#"`[^`\n]+`"#, 0, .code),
        SyntaxHighlighter.rule(#"<!--[\s\S]*?(?:-->|\z)"#, 0, .comment),
        // Fenced code blocks last so they override everything inside them.
        SyntaxHighlighter.rule(#"^ {0,3}(```|~~~)[^\n]*\n[\s\S]*?(?:^ {0,3}\1[ \t]*$|\z)"#, 0, .code),
    ]

    private static let yamlValueStart = #"(?<=[:\-\[,{][ \t]|[\[,{])"#
    private static let yamlValueEnd = #"(?=[ \t]*(?:#.*)?$|[ \t]*[,\]}])"#

    private static let yamlRules: [Rule] = [
        SyntaxHighlighter.rule(#""(?:\\.|[^"\\\n])*"|'(?:''|[^'\n])*'"#, 0, .string),
        SyntaxHighlighter.rule(SyntaxHighlighter.yamlValueStart + #"[-+]?(?:\d[\d_]*(?:\.\d*)?(?:[eE][-+]?\d+)?|0x[0-9a-fA-F]+|0o[0-7]+|\.inf|\.nan)"# + SyntaxHighlighter.yamlValueEnd, 0, .number),
        SyntaxHighlighter.rule(SyntaxHighlighter.yamlValueStart + #"(?i:true|false|null|yes|no|on|off|~)"# + SyntaxHighlighter.yamlValueEnd, 0, .literal),
        SyntaxHighlighter.rule(#"(?<=[ \t:\-]|^)[&*][\w.-]+"#, 0, .variable),
        SyntaxHighlighter.rule(#"(?<=[ \t])!!?[\w/.-]*"#, 0, .type),
        SyntaxHighlighter.rule(#"^(?:---|\.\.\.)(?=[ \t]*$)"#, 0, .punctuation),
        SyntaxHighlighter.rule(#"^[ \t]*-(?=[ \t]|$)"#, 0, .punctuation),
        SyntaxHighlighter.rule(#"(?<=:[ \t])[|>][-+0-9]*(?=[ \t]*$)"#, 0, .punctuation),
        SyntaxHighlighter.rule(#"^[ \t]*(?:-[ \t]+)*("[^"\n]*"|'[^'\n]*'|[^\s#'"\-?:,\[\]{}][^#\n]*?|-[^\s#][^#\n]*?)[ \t]*:(?=[ \t]|$)"#, 1, .key),
        SyntaxHighlighter.rule(#"(?:^|(?<=[ \t]))#.*$"#, 0, .comment),
    ]

    private static let configValueStart = #"(?<=[=:,\[][ \t]|[=:,\[])"#
    private static let configValueEnd = #"(?=[ \t]*(?:[#;].*)?$|[ \t]*[,\]])"#

    private static let configRules: [Rule] = [
        SyntaxHighlighter.rule(#""(?:\\.|[^"\\\n])*"|'[^'\n]*'"#, 0, .string),
        SyntaxHighlighter.rule(SyntaxHighlighter.configValueStart + #"[-+]?\d[\d_]*(?:\.\d+)?(?:[eE][-+]?\d+)?"# + SyntaxHighlighter.configValueEnd, 0, .number),
        SyntaxHighlighter.rule(SyntaxHighlighter.configValueStart + #"(?i:true|false|yes|no|on|off|null|none)"# + SyntaxHighlighter.configValueEnd, 0, .literal),
        SyntaxHighlighter.rule(#"\$\{[^}\n]*\}|\$[A-Za-z_]\w*"#, 0, .variable),
        SyntaxHighlighter.rule(#"^[ \t]*\[\[?[^\]\n]*\]\]?(?=[ \t]*(?:[#;].*)?$)"#, 0, .tag),
        SyntaxHighlighter.rule(#"^[ \t]*(?:export[ \t]+)?([^\s=#;\[][^=\n]*?)[ \t]*(?==)"#, 1, .key),
        SyntaxHighlighter.rule(#"^[ \t]*[#;].*$"#, 0, .comment),
    ]
}
