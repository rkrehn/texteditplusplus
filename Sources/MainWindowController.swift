import AppKit

/// Shown when every tab has been closed.
private final class EmptyStateView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        let title = NSTextField(labelWithString: "No open documents")
        title.font = .systemFont(ofSize: 15, weight: .medium)
        title.textColor = .secondaryLabelColor
        let hint = NSTextField(labelWithString: "⌘N new tab   ·   ⌘O open a file   ·   or drop files here")
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .tertiaryLabelColor
        let stack = NSStackView(views: [title, hint])
        stack.orientation = .vertical
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        NSBezierPath(rect: bounds).addClip()
        Theme.background.setFill()
        bounds.fill()
    }

    private func urls(_ info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                             options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { urls(sender).isEmpty ? [] : .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let list = urls(sender)
        list.forEach { (NSApp.delegate as? AppDelegate)?.openFile($0) }
        return !list.isEmpty
    }
}

/// The app's single window: a tab bar on top and the selected tab's editor below.
/// Closing the window (red button) quits the app after backing up every tab;
/// closing a tab (its ×, ⌘W) asks about that document only.
final class MainWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    static let frameName = "TextEditPlusPlusMainWindow"

    let tabBar = TabBarView()
    private let container = NSView()
    private let emptyView = EmptyStateView(frame: .zero)
    private(set) var tabs: [EditorTab] = []
    private(set) var selectedIndex = -1
    private var currentView: NSView?

    var activeTab: EditorTab? { tabs.indices.contains(selectedIndex) ? tabs[selectedIndex] : nil }
    private var appDelegate: AppDelegate? { NSApp.delegate as? AppDelegate }

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        window.minSize = NSSize(width: 480, height: 280)
        window.isRestorable = false
        window.title = "TextEdit++"
        super.init(window: window)
        window.delegate = self

        let content = NSView()
        window.contentView = content
        for v in [tabBar, container] {
            v.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(v)
        }
        NSLayoutConstraint.activate([
            tabBar.topAnchor.constraint(equalTo: content.topAnchor),
            tabBar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            tabBar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            tabBar.heightAnchor.constraint(equalToConstant: TabBarView.height),
            container.topAnchor.constraint(equalTo: tabBar.bottomAnchor),
            container.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            container.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])

        tabBar.onSelect = { [weak self] i in self?.select(index: i) }
        tabBar.onClose = { [weak self] i in self?.closeTab(at: i) }
        tabBar.onNew = { [weak self] in self?.appDelegate?.newTab(nil) }
        tabBar.onMove = { [weak self] from, to in self?.moveTab(from: from, to: to) }
        tabBar.menuProvider = { [weak self] i in self?.contextMenu(for: i) }

        if !window.setFrameUsingName(MainWindowController.frameName) { window.center() }
        _ = window.setFrameAutosaveName(MainWindowController.frameName)
        showContent(emptyView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: Tab management

    /// Adds a tab right after the current one (or at the end while restoring a session).
    func add(_ tab: EditorTab, select shouldSelect: Bool = true, atEnd: Bool = false) {
        tab.host = self
        let index = (atEnd || selectedIndex < 0) ? tabs.count : selectedIndex + 1
        tabs.insert(tab, at: index)
        if selectedIndex >= index && !shouldSelect { selectedIndex += 1 }
        if shouldSelect { select(index: index) } else { refreshTabBar() }
    }

    func select(_ tab: EditorTab) {
        if let i = tabs.firstIndex(where: { $0 === tab }) { select(index: i) }
    }

    func select(index: Int) {
        guard tabs.indices.contains(index) else { return }
        let changed = index != selectedIndex || currentView !== tabs[index].view
        selectedIndex = index
        if changed {
            showContent(tabs[index].view)
            tabs[index].didBecomeActive()
        }
        refreshTabBar()
        updateWindowTitle()
    }

    private func showContent(_ view: NSView) {
        currentView?.removeFromSuperview()
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        currentView = view
    }

    /// Closes one tab, asking to save it first if it has changes.
    @discardableResult
    func closeTab(at index: Int) -> Bool {
        guard tabs.indices.contains(index) else { return false }
        let tab = tabs[index]
        guard tab.confirmClose() else { return false }
        guard let i = tabs.firstIndex(where: { $0 === tab }) else { return true }
        tab.teardown()
        tabs.remove(at: i)
        if tab.view === currentView {
            currentView?.removeFromSuperview()
            currentView = nil
        }
        if tabs.isEmpty {
            selectedIndex = -1
            showContent(emptyView)
            window?.makeFirstResponder(nil)
            refreshTabBar()
            updateWindowTitle()
        } else {
            let next = i < selectedIndex ? selectedIndex - 1 : min(i, tabs.count - 1)
            selectedIndex = -1
            select(index: next)
        }
        appDelegate?.sessionNeedsSave()
        return true
    }

    private func moveTab(from: Int, to: Int) {
        guard tabs.indices.contains(from), tabs.indices.contains(to) else { return }
        let selected = activeTab
        let tab = tabs.remove(at: from)
        tabs.insert(tab, at: to)
        if let s = selected, let i = tabs.firstIndex(where: { $0 === s }) { selectedIndex = i }
        refreshTabBar()
        appDelegate?.sessionNeedsSave()
    }

    /// Called by a tab when its title or saved state changes.
    func tabDidChange(_ tab: EditorTab) {
        refreshTabBar()
        if tab === activeTab { updateWindowTitle() }
    }

    func refreshTabBar() {
        tabBar.items = tabs.map {
            TabBarView.Item(title: $0.displayName, dirty: $0.isDirty, toolTip: $0.fileURL?.path ?? $0.displayName)
        }
        tabBar.selectedIndex = selectedIndex
    }

    private func updateWindowTitle() {
        guard let window = window else { return }
        if let tab = activeTab {
            window.title = tab.displayName
            window.representedURL = tab.fileURL
            window.isDocumentEdited = tab.isDirty
        } else {
            window.title = "TextEdit++"
            window.representedURL = nil
            window.isDocumentEdited = false
        }
    }

    private func contextMenu(for index: Int) -> NSMenu {
        let menu = NSMenu()
        func item(_ title: String, _ handler: @escaping () -> Void) {
            let mi = NSMenuItem(title: title, action: #selector(runMenuClosure(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = handler
            menu.addItem(mi)
        }
        let tab = tabs[index]
        item("Close") { [weak self] in
            if let i = self?.tabs.firstIndex(where: { $0 === tab }) { self?.closeTab(at: i) }
        }
        item("Close Others") { [weak self] in
            guard let self = self else { return }
            for other in self.tabs where other !== tab {
                if let i = self.tabs.firstIndex(where: { $0 === other }), !self.closeTab(at: i) { break }
            }
        }
        item("Close Tabs to the Right") { [weak self] in
            guard let self = self, let start = self.tabs.firstIndex(where: { $0 === tab }) else { return }
            for other in self.tabs[(start + 1)...] {
                if let i = self.tabs.firstIndex(where: { $0 === other }), !self.closeTab(at: i) { break }
            }
        }
        if let url = tab.fileURL {
            menu.addItem(.separator())
            item("Copy Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.path, forType: .string)
            }
            item("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
        return menu
    }

    @objc private func runMenuClosure(_ sender: NSMenuItem) {
        (sender.representedObject as? () -> Void)?()
    }

    // MARK: Window delegate

    /// The red close button quits the app; every tab (saved or not) comes back next launch.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        NSApp.terminate(nil)
        return false
    }

    // MARK: Menu actions (reached through the responder chain)

    @objc func closeCurrentTab(_ sender: Any?) {
        if selectedIndex >= 0 { closeTab(at: selectedIndex) } else { NSSound.beep() }
    }
    @objc func selectNextDocumentTab(_ sender: Any?) {
        guard !tabs.isEmpty else { return }
        select(index: (selectedIndex + 1) % tabs.count)
    }
    @objc func selectPreviousDocumentTab(_ sender: Any?) {
        guard !tabs.isEmpty else { return }
        select(index: (selectedIndex - 1 + tabs.count) % tabs.count)
    }
    @objc func selectTabByNumber(_ sender: NSMenuItem) {
        // ⌘1…⌘8 pick that tab, ⌘9 the last one (like browsers).
        guard !tabs.isEmpty else { return }
        select(index: sender.tag == 9 ? tabs.count - 1 : min(sender.tag - 1, tabs.count - 1))
    }

    @objc func saveFile(_ sender: Any?) { activeTab?.save() }
    @objc func saveFileAs(_ sender: Any?) { activeTab?.saveAs() }
    @objc func reloadFromDisk(_ sender: Any?) { activeTab?.reloadFromDisk() }
    @objc func goToLine(_ sender: Any?) { activeTab?.goToLine() }
    @objc func formatJSON(_ sender: Any?) { activeTab?.transformJSON(minify: false) }
    @objc func minifyJSON(_ sender: Any?) { activeTab?.transformJSON(minify: true) }
    @objc func validateJSON(_ sender: Any?) { activeTab?.validateJSON() }
    @objc func setLanguageFromMenu(_ sender: NSMenuItem) {
        if let lang = Language(rawValue: sender.tag) { activeTab?.setLanguage(lang, lockedByUser: true) }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(setLanguageFromMenu(_:)):
            menuItem.state = activeTab?.language.rawValue == menuItem.tag ? .on : .off
            return activeTab != nil
        case #selector(reloadFromDisk(_:)):
            return activeTab?.fileURL != nil
        case #selector(saveFile(_:)), #selector(saveFileAs(_:)), #selector(goToLine(_:)),
             #selector(formatJSON(_:)), #selector(minifyJSON(_:)), #selector(validateJSON(_:)),
             #selector(closeCurrentTab(_:)):
            return activeTab != nil
        case #selector(selectNextDocumentTab(_:)), #selector(selectPreviousDocumentTab(_:)), #selector(selectTabByNumber(_:)):
            return tabs.count > 1
        default:
            return true
        }
    }
}
