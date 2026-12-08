import AppKit

/// App-wide preferences persisted in UserDefaults.
enum Settings {
    private static let d = UserDefaults.standard

    static func registerDefaults() {
        d.register(defaults: [
            "fontSize": 13.0,
            "wordWrap": false,
            "tabWidth": 4,
            "useSpaces": true,
            "highlightCurrentLine": true,
        ])
    }

    /// One-time copy of preferences from the app's previous name (TabPad).
    static func migrateFromTabPad() {
        guard !d.bool(forKey: "migratedFromTabPad") else { return }
        if let old = d.persistentDomain(forName: "local.tabpad.editor") {
            for key in ["fontSize", "wordWrap", "tabWidth", "useSpaces", "highlightCurrentLine", "recentFiles", "sessionFiles"] {
                if let value = old[key], d.object(forKey: key) == nil { d.set(value, forKey: key) }
            }
            if let frame = old["NSWindow Frame TabPadMainWindow"] {
                d.set(frame, forKey: "NSWindow Frame TextEditPlusPlusMainWindow")
            }
        }
        d.set(true, forKey: "migratedFromTabPad")
    }

    static var fontSize: CGFloat {
        get { CGFloat(d.double(forKey: "fontSize")) }
        set { d.set(Double(min(max(newValue, 8), 48)), forKey: "fontSize") }
    }
    static var wordWrap: Bool {
        get { d.bool(forKey: "wordWrap") }
        set { d.set(newValue, forKey: "wordWrap") }
    }
    static var tabWidth: Int {
        get { max(1, d.integer(forKey: "tabWidth")) }
        set { d.set(newValue, forKey: "tabWidth") }
    }
    static var useSpaces: Bool {
        get { d.bool(forKey: "useSpaces") }
        set { d.set(newValue, forKey: "useSpaces") }
    }
    static var highlightCurrentLine: Bool {
        get { d.bool(forKey: "highlightCurrentLine") }
        set { d.set(newValue, forKey: "highlightCurrentLine") }
    }
    static var sessionFiles: [String] {
        get { d.stringArray(forKey: "sessionFiles") ?? [] }
        set { d.set(newValue, forKey: "sessionFiles") }
    }
    static var recentFiles: [String] {
        get { d.stringArray(forKey: "recentFiles") ?? [] }
        set { d.set(newValue, forKey: "recentFiles") }
    }

    static var indentUnit: String {
        useSpaces ? String(repeating: " ", count: tabWidth) : "\t"
    }

    static var font: NSFont {
        NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
    }

    static func addRecent(_ url: URL) {
        var r = recentFiles.filter { $0 != url.path }
        r.insert(url.path, at: 0)
        recentFiles = Array(r.prefix(20))
    }
}
