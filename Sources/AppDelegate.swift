import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private(set) var mainWindow: MainWindowController!
    private var didFinishLaunching = false
    private var pendingOpenURLs: [URL] = []
    /// True when another TextEdit++ was already running at launch; this copy just hands its files over and quits.
    private var isSecondaryInstance = false
    private static let openFilesNotification = Notification.Name("local.texteditplusplus.editor.openFiles")
    private let recentMenu = NSMenu(title: "Open Recent")

    private var tabs: [EditorTab] { mainWindow?.tabs ?? [] }
    private var activeTab: EditorTab? { mainWindow?.activeTab }

    // MARK: Lifecycle

    func applicationWillFinishLaunching(_ notification: Notification) {
        if otherRunningInstance() != nil {
            isSecondaryInstance = true
            NSApp.setActivationPolicy(.prohibited)   // no second Dock icon
            return
        }
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(handleForwardedFiles(_:)),
            name: AppDelegate.openFilesNotification, object: nil)
        Settings.migrateFromTabPad()
        SessionStore.migrateFromTabPad()
        Settings.registerDefaults()
        NSWindow.allowsAutomaticWindowTabbing = false
        buildMainMenu()
        mainWindow = MainWindowController()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        didFinishLaunching = true

        if isSecondaryInstance {
            let args = CommandLine.arguments.dropFirst()
                .filter { !$0.hasPrefix("-") && FileManager.default.fileExists(atPath: $0) }
                .map { URL(fileURLWithPath: $0) }
            forwardToRunningInstance(pendingOpenURLs + args)
            pendingOpenURLs.removeAll()
            // Give Finder a moment to deliver any late "open" events, then quit.
            perform(#selector(quitSecondaryInstance), with: nil, afterDelay: 0.6)
            return
        }

        // 1. Restore the previous session's tabs, including unsaved text.
        restoreSession()
        // 2. Files passed on the command line.
        for arg in CommandLine.arguments.dropFirst() where !arg.hasPrefix("-") {
            let url = URL(fileURLWithPath: arg)
            if FileManager.default.fileExists(atPath: url.path) { openFile(url, quiet: true) }
        }
        // 3. Files Finder asked us to open during launch (opened last so they get focus).
        pendingOpenURLs.forEach { openFile($0) }
        pendingOpenURLs.removeAll()

        if tabs.isEmpty { newTab(nil) }
        mainWindow.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if isSecondaryInstance && didFinishLaunching {
            forwardToRunningInstance(urls)
        } else if didFinishLaunching {
            urls.forEach { openFile($0) }
            mainWindow.showWindow(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            pendingOpenURLs.append(contentsOf: urls)
        }
    }

    /// Quitting (⌘Q or the window's red button) never asks about unsaved work:
    /// every tab is backed up and restored on the next launch.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if isSecondaryInstance { return .terminateNow }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(saveSession), object: nil)
        saveSession()
        return .terminateNow
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        mainWindow?.showWindow(nil)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // MARK: Session (tabs + unsaved text survive quitting)

    /// Debounced: called whenever a tab's text changes, a tab opens/closes/moves, or a file is saved.
    func sessionNeedsSave() {
        guard didFinishLaunching, !isSecondaryInstance else { return }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(saveSession), object: nil)
        perform(#selector(saveSession), with: nil, afterDelay: 2.0, inModes: [.common])
    }

    @objc func saveSession() {
        guard !isSecondaryInstance, mainWindow != nil else { return }
        let active = activeTab
        var entries: [SessionEntry] = []
        var selected = 0
        for tab in tabs {
            guard let entry = tab.makeSessionEntry() else { continue }
            if tab === active { selected = entries.count }
            entries.append(entry)
        }
        SessionStore.save(SessionState(entries: entries, selectedIndex: selected))
    }

    private func restoreSession() {
        guard let state = SessionStore.load() else {
            // TabPad 1.x only remembered file paths.
            for path in Settings.sessionFiles where FileManager.default.fileExists(atPath: path) {
                openFile(URL(fileURLWithPath: path), quiet: true)
            }
            return
        }
        var selectedTab: EditorTab?
        for (index, entry) in state.entries.enumerated() {
            let backup = entry.backupFile.flatMap { SessionStore.readBackup($0) }
            let tab = EditorTab(untitledNumber: entry.untitledNumber)
            if let path = entry.path {
                let url = URL(fileURLWithPath: path)
                if let text = backup {
                    tab.restoreUnsaved(url: url, text: text, entry: entry)
                } else if let file = try? FileIO.read(url) {
                    tab.load(url: url, file: file)
                    tab.applySessionState(entry)
                } else {
                    continue    // file is gone and there were no unsaved changes
                }
            } else {
                guard let text = backup, !text.isEmpty else { continue }
                tab.restoreUnsaved(url: nil, text: text, entry: entry)
            }
            mainWindow.add(tab, select: false, atEnd: true)
            if index == state.selectedIndex { selectedTab = tab }
        }
        if let tab = selectedTab ?? tabs.first { mainWindow.select(tab) }
    }

    // MARK: Single instance

    private func otherRunningInstance() -> NSRunningApplication? {
        guard let id = Bundle.main.bundleIdentifier else { return nil }
        let me = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .first { $0.processIdentifier != me && !$0.isTerminated }
    }

    private func forwardToRunningInstance(_ urls: [URL]) {
        let paths = urls.map { $0.path }
        DistributedNotificationCenter.default().postNotificationName(
            AppDelegate.openFilesNotification, object: nil,
            userInfo: ["paths": paths], deliverImmediately: true)
        otherRunningInstance()?.activate(options: [.activateIgnoringOtherApps])
    }

    @objc private func quitSecondaryInstance() {
        NSApp.terminate(nil)
    }

    /// Files handed over by a second copy that was launched while this one was running.
    @objc private func handleForwardedFiles(_ note: Notification) {
        let paths = note.userInfo?["paths"] as? [String] ?? []
        paths.forEach { openFile(URL(fileURLWithPath: $0)) }
        mainWindow?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: Tabs

    private func nextUntitledNumber() -> Int {
        let used = Set(tabs.filter { $0.fileURL == nil }.map { $0.untitledNumber })
        var n = 1
        while used.contains(n) { n += 1 }
        return n
    }

    @discardableResult
    func openFile(_ url: URL, quiet: Bool = false) -> Bool {
        let target = url.standardizedFileURL.resolvingSymlinksInPath()
        if let existing = tabs.first(where: { $0.fileURL?.standardizedFileURL.resolvingSymlinksInPath() == target }) {
            mainWindow.select(existing)
            return true
        }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: target.path, isDirectory: &isDir), !isDir.boolValue else {
            if !quiet {
                let alert = NSAlert()
                alert.messageText = "Can’t open “\(target.lastPathComponent)”"
                alert.informativeText = isDir.boolValue ? "It is a folder." : "The file doesn’t exist."
                alert.runModal()
            }
            return false
        }
        do {
            let file = try FileIO.read(target)
            if let current = activeTab, current.isPristineUntitled {
                current.load(url: target, file: file)    // reuse an empty "new 1" tab, like Notepad++
            } else {
                let tab = EditorTab(untitledNumber: 0)
                tab.load(url: target, file: file)
                mainWindow.add(tab)
            }
            Settings.addRecent(target)
            sessionNeedsSave()
            return true
        } catch {
            if !quiet { NSAlert(error: error).runModal() }
            return false
        }
    }

    // MARK: File actions

    @objc func newTab(_ sender: Any?) {
        mainWindow.add(EditorTab(untitledNumber: nextUntitledNumber()))
        mainWindow.showWindow(nil)
    }

    @objc func showOpenPanel(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        if let url = activeTab?.fileURL { panel.directoryURL = url.deletingLastPathComponent() }
        guard panel.runModal() == .OK else { return }
        panel.urls.forEach { openFile($0) }
    }

    @objc func openRecent(_ sender: NSMenuItem) {
        guard let path = sender.representedObject as? String else { return }
        if !openFile(URL(fileURLWithPath: path)) {
            Settings.recentFiles = Settings.recentFiles.filter { $0 != path }
        }
    }

    @objc func clearRecent(_ sender: Any?) {
        Settings.recentFiles = []
    }

    @objc func saveAll(_ sender: Any?) {
        for tab in tabs where tab.isDirty { tab.save() }
    }

    // MARK: View settings

    private func applySettingsToAll() {
        tabs.forEach { $0.applySettings() }
    }

    @objc func toggleWordWrap(_ sender: Any?) {
        Settings.wordWrap.toggle(); applySettingsToAll()
    }
    @objc func biggerFont(_ sender: Any?) {
        Settings.fontSize += 1; applySettingsToAll()
    }
    @objc func smallerFont(_ sender: Any?) {
        Settings.fontSize -= 1; applySettingsToAll()
    }
    @objc func resetFontSize(_ sender: Any?) {
        Settings.fontSize = 13; applySettingsToAll()
    }
    @objc func setTabWidth(_ sender: NSMenuItem) {
        Settings.tabWidth = sender.tag; applySettingsToAll()
    }
    @objc func toggleIndentWithSpaces(_ sender: Any?) {
        Settings.useSpaces.toggle(); applySettingsToAll()
    }
    @objc func toggleCurrentLineHighlight(_ sender: Any?) {
        Settings.highlightCurrentLine.toggle(); applySettingsToAll()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleWordWrap(_:)):
            menuItem.state = Settings.wordWrap ? .on : .off
        case #selector(setTabWidth(_:)):
            menuItem.state = Settings.tabWidth == menuItem.tag ? .on : .off
        case #selector(toggleIndentWithSpaces(_:)):
            menuItem.state = Settings.useSpaces ? .on : .off
        case #selector(toggleCurrentLineHighlight(_:)):
            menuItem.state = Settings.highlightCurrentLine ? .on : .off
        case #selector(saveAll(_:)):
            return tabs.contains { $0.isDirty }
        default:
            break
        }
        return true
    }

    // MARK: Open Recent menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === recentMenu else { return }
        menu.removeAllItems()
        let recents = Settings.recentFiles
        if recents.isEmpty {
            let empty = NSMenuItem(title: "No Recent Files", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        for path in recents {
            let url = URL(fileURLWithPath: path)
            let title = "\(url.lastPathComponent)  —  \(url.deletingLastPathComponent().lastPathComponent)"
            let item = NSMenuItem(title: title, action: #selector(openRecent(_:)), keyEquivalent: "")
            item.representedObject = path
            item.toolTip = path
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let clear = NSMenuItem(title: "Clear Menu", action: #selector(clearRecent(_:)), keyEquivalent: "")
        clear.target = self
        menu.addItem(clear)
    }

    // MARK: Main menu

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector?, _ key: String = "",
                     _ mods: NSEvent.ModifierFlags = [.command], tag: Int = 0) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = mods
        item.tag = tag
        menu.addItem(item)
        return item
    }

    private func submenu(_ parent: NSMenu, _ title: String) -> NSMenu {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        item.submenu = menu
        parent.addItem(item)
        return menu
    }

    private func buildMainMenu() {
        let main = NSMenu()
        let finder = #selector(NSResponder.performTextFinderAction(_:))
        typealias W = MainWindowController

        // App
        let appMenu = submenu(main, "TextEdit++")
        add(appMenu, "About TextEdit++", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
        appMenu.addItem(.separator())
        let services = submenu(appMenu, "Services")
        NSApp.servicesMenu = services
        appMenu.addItem(.separator())
        add(appMenu, "Hide TextEdit++", #selector(NSApplication.hide(_:)), "h")
        add(appMenu, "Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
        add(appMenu, "Show All", #selector(NSApplication.unhideAllApplications(_:)))
        appMenu.addItem(.separator())
        add(appMenu, "Quit TextEdit++", #selector(NSApplication.terminate(_:)), "q")

        // File
        let file = submenu(main, "File")
        add(file, "New Tab", #selector(newTab(_:)), "n")
        let newAlt = add(file, "New Tab", #selector(newTab(_:)), "t")
        newAlt.isHidden = true
        newAlt.allowsKeyEquivalentWhenHidden = true
        add(file, "Open…", #selector(showOpenPanel(_:)), "o")
        let recentItem = NSMenuItem(title: "Open Recent", action: nil, keyEquivalent: "")
        recentMenu.delegate = self
        recentItem.submenu = recentMenu
        file.addItem(recentItem)
        file.addItem(.separator())
        add(file, "Save", #selector(W.saveFile(_:)), "s")
        add(file, "Save As…", #selector(W.saveFileAs(_:)), "s", [.command, .shift])
        add(file, "Save All", #selector(saveAll(_:)), "s", [.command, .option])
        add(file, "Reload from Disk", #selector(W.reloadFromDisk(_:)))
        file.addItem(.separator())
        add(file, "Close Tab", #selector(W.closeCurrentTab(_:)), "w")
        add(file, "Close Window (keeps all tabs for next time)", #selector(NSWindow.performClose(_:)), "w", [.command, .shift])

        // Edit
        let edit = submenu(main, "Edit")
        add(edit, "Undo", Selector(("undo:")), "z")
        add(edit, "Redo", Selector(("redo:")), "z", [.command, .shift])
        edit.addItem(.separator())
        add(edit, "Cut", #selector(NSText.cut(_:)), "x")
        add(edit, "Copy", #selector(NSText.copy(_:)), "c")
        add(edit, "Paste", #selector(NSText.paste(_:)), "v")
        add(edit, "Select All", #selector(NSText.selectAll(_:)), "a")
        edit.addItem(.separator())
        let find = submenu(edit, "Find")
        add(find, "Find…", finder, "f", tag: NSTextFinder.Action.showFindInterface.rawValue)
        add(find, "Find and Replace…", finder, "f", [.command, .option], tag: NSTextFinder.Action.showReplaceInterface.rawValue)
        add(find, "Find Next", finder, "g", tag: NSTextFinder.Action.nextMatch.rawValue)
        add(find, "Find Previous", finder, "g", [.command, .shift], tag: NSTextFinder.Action.previousMatch.rawValue)
        add(find, "Use Selection for Find", finder, "e", tag: NSTextFinder.Action.setSearchString.rawValue)
        add(edit, "Go to Line…", #selector(W.goToLine(_:)), "l")
        edit.addItem(.separator())
        add(edit, "Duplicate Line", #selector(EditorTextView.duplicateLine(_:)), "d")
        add(edit, "Toggle Comment", #selector(EditorTextView.toggleLineComment(_:)), "/")
        add(edit, "Indent", #selector(EditorTextView.shiftRight(_:)), "]")
        add(edit, "Outdent", #selector(EditorTextView.shiftLeft(_:)), "[")

        // View
        let view = submenu(main, "View")
        add(view, "Word Wrap", #selector(toggleWordWrap(_:)), "z", [.option])
        add(view, "Highlight Current Line", #selector(toggleCurrentLineHighlight(_:)))
        view.addItem(.separator())
        add(view, "Zoom In", #selector(biggerFont(_:)), "=")
        let zoomAlt = add(view, "Zoom In", #selector(biggerFont(_:)), "+")
        zoomAlt.isHidden = true
        zoomAlt.allowsKeyEquivalentWhenHidden = true
        add(view, "Zoom Out", #selector(smallerFont(_:)), "-")
        add(view, "Actual Size", #selector(resetFontSize(_:)), "0")
        view.addItem(.separator())
        let tabWidths = submenu(view, "Tab Width")
        for w in [2, 4, 8] { add(tabWidths, "\(w) Spaces", #selector(setTabWidth(_:)), tag: w) }
        add(view, "Indent Using Spaces", #selector(toggleIndentWithSpaces(_:)))

        // Language
        let lang = submenu(main, "Language")
        for (i, l) in Language.allCases.enumerated() {
            if l == .xml || l == .python || l == .csharp || l == .config { lang.addItem(.separator()) }
            add(lang, l.displayName, #selector(W.setLanguageFromMenu(_:)),
                i < 9 ? "\(i + 1)" : "", [.command, .option], tag: l.rawValue)
        }
        lang.addItem(.separator())
        add(lang, "Format JSON", #selector(W.formatJSON(_:)), "j", [.command, .shift])
        add(lang, "Minify JSON", #selector(W.minifyJSON(_:)), "j", [.command, .shift, .option])
        add(lang, "Validate JSON", #selector(W.validateJSON(_:)), "j", [.command, .option])

        // Window
        let window = submenu(main, "Window")
        add(window, "Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
        add(window, "Zoom", #selector(NSWindow.performZoom(_:)))
        window.addItem(.separator())
        add(window, "Next Tab", #selector(W.selectNextDocumentTab(_:)), "\t", [.control])
        add(window, "Previous Tab", #selector(W.selectPreviousDocumentTab(_:)), "\t", [.control, .shift])
        let nextAlt = add(window, "Next Tab", #selector(W.selectNextDocumentTab(_:)), "}")
        nextAlt.isHidden = true
        nextAlt.allowsKeyEquivalentWhenHidden = true
        let prevAlt = add(window, "Previous Tab", #selector(W.selectPreviousDocumentTab(_:)), "{")
        prevAlt.isHidden = true
        prevAlt.allowsKeyEquivalentWhenHidden = true
        let numbers = submenu(window, "Go to Tab")
        for n in 1...9 {
            add(numbers, n == 9 ? "Last Tab" : "Tab \(n)", #selector(W.selectTabByNumber(_:)), "\(n)", tag: n)
        }
        window.addItem(.separator())
        add(window, "Bring All to Front", #selector(NSApplication.arrangeInFront(_:)))
        NSApp.windowsMenu = window

        NSApp.mainMenu = main
    }
}
