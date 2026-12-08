import AppKit

/// Colors adapt automatically to Light / Dark mode.
enum Theme {
    static func hex(_ h: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((h >> 16) & 0xFF) / 255,
                green: CGFloat((h >> 8) & 0xFF) / 255,
                blue: CGFloat(h & 0xFF) / 255,
                alpha: 1)
    }

    static func dynamic(_ light: UInt32, _ dark: UInt32) -> NSColor {
        let l = hex(light), d = hex(dark)
        return NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? d : l
        }
    }

    static let text            = dynamic(0x1F2328, 0xD4D4D4)
    static let background      = dynamic(0xFFFFFF, 0x1E1E1E)
    static let currentLine     = dynamic(0xF0F5FF, 0x2A2D2E)
    static let gutterBackground = dynamic(0xF5F5F5, 0x252526)
    static let gutterBorder    = dynamic(0xE1E1E1, 0x333333)
    static let gutterText      = dynamic(0x9A9A9A, 0x6E7681)
    static let gutterCurrent   = dynamic(0x1F2328, 0xC6C6C6)
    static let tabBarBackground = dynamic(0xECECEC, 0x181818)
    static let tabHover        = dynamic(0xE2E2E2, 0x232323)
    static let tabCloseHover   = dynamic(0xD0D0D0, 0x3A3A3A)

    static let key             = dynamic(0x0451A5, 0x9CDCFE)
    static let string          = dynamic(0xA31515, 0xCE9178)
    static let number          = dynamic(0x098658, 0xB5CEA8)
    static let literal         = dynamic(0x0000FF, 0x569CD6)
    static let keyword         = dynamic(0xAF00DB, 0xC586C0)
    static let function        = dynamic(0x795E26, 0xDCDCAA)
    static let comment         = dynamic(0x008000, 0x6A9955)
    static let punctuation     = dynamic(0x6E7781, 0x8B8B8B)
    static let regex           = dynamic(0x811F3F, 0xD16969)
    static let heading         = dynamic(0x0550AE, 0x569CD6)
    static let link            = dynamic(0x0969DA, 0x4FC1FF)
    static let code            = dynamic(0x953800, 0xCE9178)
    static let type            = dynamic(0x267F99, 0x4EC9B0)
    static let tag             = dynamic(0x800000, 0x569CD6)
    static let attribute       = dynamic(0xE50000, 0x9CDCFE)
    static let variable        = dynamic(0x001080, 0x9CDCFE)
    static let brackets: [NSColor] = [
        dynamic(0xB08800, 0xFFD700),
        dynamic(0x9A3FAE, 0xDA70D6),
        dynamic(0x0B6BCB, 0x179FFF),
    ]

    static func color(for kind: TokenKind) -> NSColor? {
        switch kind {
        case .key: return key
        case .string: return string
        case .number: return number
        case .literal: return literal
        case .keyword: return keyword
        case .function: return function
        case .comment: return comment
        case .punctuation: return punctuation
        case .regex: return regex
        case .type: return type
        case .tag: return tag
        case .attribute: return attribute
        case .variable: return variable
        case .bracket(let depth): return brackets[depth % brackets.count]
        case .heading: return heading
        case .strong, .emphasis: return nil
        case .code: return code
        case .link: return link
        case .quote: return comment
        case .listMarker: return keyword
        }
    }
}
