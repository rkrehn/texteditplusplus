import Foundation

/// One tab as remembered between launches.
struct SessionEntry: Codable {
    var path: String?            // nil for an untitled tab
    var untitledNumber: Int
    var backupFile: String?      // unsaved contents, stored in the Backups folder
    var language: Int
    var languageLocked: Bool
    var caret: Int
    var encoding: UInt
    var hasBOM: Bool
}

struct SessionState: Codable {
    var entries: [SessionEntry]
    var selectedIndex: Int
}

/// Session + unsaved-tab backups in ~/Library/Application Support/TextEdit++/.
enum SessionStore {
    private static var supportURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }
    static var baseURL: URL { supportURL.appendingPathComponent("TextEdit++", isDirectory: true) }

    /// Carries over open tabs and unsaved backups from the app's previous name (TabPad).
    static func migrateFromTabPad() {
        let fm = FileManager.default
        let old = supportURL.appendingPathComponent("TabPad", isDirectory: true)
        guard !fm.fileExists(atPath: baseURL.path), fm.fileExists(atPath: old.path) else { return }
        try? fm.copyItem(at: old, to: baseURL)
    }
    static var backupsURL: URL { baseURL.appendingPathComponent("Backups", isDirectory: true) }
    static var sessionURL: URL { baseURL.appendingPathComponent("session.json") }

    static func backupURL(_ name: String) -> URL { backupsURL.appendingPathComponent(name) }

    private static func ensureDirectories() {
        try? FileManager.default.createDirectory(at: backupsURL, withIntermediateDirectories: true)
    }

    static func load() -> SessionState? {
        guard let data = try? Data(contentsOf: sessionURL) else { return nil }
        return try? JSONDecoder().decode(SessionState.self, from: data)
    }

    static func readBackup(_ name: String) -> String? {
        try? String(contentsOf: backupURL(name), encoding: .utf8)
    }

    static func backupExists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: backupURL(name).path)
    }

    static func writeBackup(_ text: String, name: String) throws {
        ensureDirectories()
        try Data(text.utf8).write(to: backupURL(name), options: .atomic)
    }

    /// Writes the session and deletes backups no tab refers to any more.
    static func save(_ state: SessionState) {
        ensureDirectories()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(state) {
            try? data.write(to: sessionURL, options: .atomic)
        }
        let keep = Set(state.entries.compactMap { $0.backupFile })
        if let files = try? FileManager.default.contentsOfDirectory(atPath: backupsURL.path) {
            for name in files where !keep.contains(name) {
                try? FileManager.default.removeItem(at: backupURL(name))
            }
        }
    }
}
