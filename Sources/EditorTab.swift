import AppKit

private final class StatusBarView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSBezierPath(rect: bounds).addClip()
        Theme.gutterBackground.setFill()
        bounds.fill()
        Theme.gutterBorder.setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }
}

/// One document tab: its editor view, status bar, file state and undo history.
/// Tabs live in the single main window and are switched by `MainWindowController`.
final class EditorTab: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
    weak var host: MainWindowController?

    private(set) var fileURL: URL?
    private(set) var untitledNumber: Int
    private(set) var language: Language = .plain
    private var encoding: String.Encoding = .utf8
    private var hasBOM = false
    private var lineEndingName = "Unix (LF)"
    private var languageLocked = false
    private var storageHasStyles = false
    private var isLoading = false
    private var baseAttributes: [NSAttributedString.Key: Any] = [:]

    // Session backup bookkeeping
    private var backupName = UUID().uuidString + ".txt"
    private var editCount = 0
    private var backedUpEditCount = -1

    /// The tab's whole UI (editor + status bar); MainWindowController puts it in the window.
    let view = NSView(frame: NSRect(x: 0, y: 0, width: 1000, height: 700))
    let textView: EditorTextView
    private let scrollView: NSScrollView
    private var ruler: LineNumberRulerView!
    private let undo = UndoManager()
    private let statusLeft = NSTextField(labelWithString: "")
    private let statusRight = NSTextField(labelWithString: "")
    private let languagePopup = NSPopUpButton(frame: .zero, pullsDown: false)

    private(set) var isDirty = false {
        didSet { if oldValue != isDirty { host?.tabDidChange(self) } }
    }
    var isPristineUntitled: Bool { fileURL == nil && !isDirty && textView.nsText.length == 0 }
    var displayName: String { fileURL?.lastPathComponent ?? "new \(untitledNumber)" }
    private var appDelegate: AppDelegate? { NSApp.delegate as? AppDelegate }
    private var window: NSWindow? { view.window ?? host?.window }

    // MARK: Init

    init(untitledNumber: Int) {
        self.untitledNumber = untitledNumber

        // TextKit 1 stack (needed for the line-number ruler and temporary-attribute highlighting).
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        layoutManager.allowsNonContiguousLayout = true
        storage.addLayoutManager(layoutManager)
        let big = CGFloat(Float.greatestFiniteMagnitude)
        let container = NSTextContainer(size: NSSize(width: big, height: big))
        container.widthTracksTextView = false
        layoutManager.addTextContainer(container)

        let sv = NSScrollView(frame: NSRect(x: 0, y: 24, width: 1000, height: 676))
        scrollView = sv
        textView = EditorTextView(frame: NSRect(origin: .zero, size: sv.contentSize), textContainer: container)
        super.init()

        configureTextView(storage: storage)
        buildLayout()
        applySettings()
        updateStatus()
    }

    private func configureTextView(storage: NSTextStorage) {
        let big = CGFloat(Float.greatestFiniteMagnitude)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: big, height: big)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = true
        textView.autoresizingMask = [.width, .height]
        textView.textContainerInset = NSSize(width: 4, height: 6)

        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFontPanel = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.drawsBackground = true
        textView.backgroundColor = Theme.background
        textView.insertionPointColor = Theme.text
        textView.delegate = self
        storage.delegate = self
        textView.onOpenFiles = { [weak self] urls in
            urls.forEach { self?.appDelegate?.openFile($0) }
        }

        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = Theme.background
        scrollView.documentView = textView

        ruler = LineNumberRulerView(textView: textView, scrollView: scrollView)
        scrollView.hasVerticalRuler = true
        scrollView.verticalRulerView = ruler
        scrollView.rulersVisible = true
    }

    private func buildLayout() {
        let status = StatusBarView()
        for v in [scrollView, status] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }

        let smallFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        for label in [statusLeft, statusRight] {
            label.font = smallFont
            label.textColor = .secondaryLabelColor
            label.lineBreakMode = .byTruncatingTail
            label.translatesAutoresizingMaskIntoConstraints = false
            status.addSubview(label)
        }
        statusLeft.setContentCompressionResistancePriority(.required, for: .horizontal)
        statusRight.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        languagePopup.addItems(withTitles: Language.allCases.map { $0.displayName })
        languagePopup.controlSize = .small
        languagePopup.font = smallFont
        languagePopup.isBordered = false
        languagePopup.target = self
        languagePopup.action = #selector(languagePopupChanged(_:))
        languagePopup.toolTip = "Syntax highlighting language"
        languagePopup.translatesAutoresizingMaskIntoConstraints = false
        status.addSubview(languagePopup)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: status.topAnchor),

            status.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            status.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            status.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            status.heightAnchor.constraint(equalToConstant: 24),

            statusLeft.leadingAnchor.constraint(equalTo: status.leadingAnchor, constant: 10),
            statusLeft.centerYAnchor.constraint(equalTo: status.centerYAnchor),

            languagePopup.trailingAnchor.constraint(equalTo: status.trailingAnchor, constant: -8),
            languagePopup.centerYAnchor.constraint(equalTo: status.centerYAnchor),

            statusRight.trailingAnchor.constraint(equalTo: languagePopup.leadingAnchor, constant: -10),
            statusRight.centerYAnchor.constraint(equalTo: status.centerYAnchor),
            statusRight.leadingAnchor.constraint(greaterThanOrEqualTo: statusLeft.trailingAnchor, constant: 16),
        ])
    }

    // MARK: Loading

    func load(url: URL, file: LoadedFile) {
        isLoading = true
        fileURL = url
        encoding = file.encoding
        hasBOM = file.hasBOM
        lineEndingName = file.text.contains("\r\n") ? "Windows (CR LF)" : "Unix (LF)"
        textView.string = file.text
        isLoading = false

        isDirty = false
        undo.removeAllActions()
        languageLocked = false
        language = Language.detect(for: url)
        textView.language = language
        textView.invalidateLineIndex()
        applyTypography()            // also re-highlights
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
        updateStatus()
        ruler.refresh()
        host?.tabDidChange(self)
    }

    // MARK: Settings / appearance

    func applySettings() {
        textView.tabWidth = Settings.tabWidth
        textView.useSpaces = Settings.useSpaces
        textView.highlightCurrentLine = Settings.highlightCurrentLine
        applyTypography()
        applyWrap(Settings.wordWrap)
        ruler.updateFont(size: Settings.fontSize)
        textView.needsDisplay = true
    }

    private func applyTypography() {
        let font = Settings.font
        let ps = NSMutableParagraphStyle()
        ps.tabStops = []
        let spaceWidth = (" " as NSString).size(withAttributes: [.font: font]).width
        ps.defaultTabInterval = spaceWidth * CGFloat(Settings.tabWidth)
        baseAttributes = [.font: font, .foregroundColor: Theme.text, .paragraphStyle: ps]

        textView.font = font
        textView.defaultParagraphStyle = ps
        textView.typingAttributes = baseAttributes
        if let storage = textView.textStorage {
            storage.beginEditing()
            storage.setAttributes(baseAttributes, range: NSRange(location: 0, length: storage.length))
            storage.endEditing()
        }
        storageHasStyles = false
        rehighlightNow()
    }

    private func applyWrap(_ wrap: Bool) {
        guard let tc = textView.textContainer else { return }
        let big = CGFloat(Float.greatestFiniteMagnitude)
        if wrap {
            scrollView.hasHorizontalScroller = false
            textView.isHorizontallyResizable = false
            textView.autoresizingMask = [.width]
            let width = scrollView.contentSize.width
            textView.frame.size.width = width
            tc.containerSize = NSSize(width: width, height: big)
            tc.widthTracksTextView = true
        } else {
            tc.widthTracksTextView = false
            tc.containerSize = NSSize(width: big, height: big)
            textView.isHorizontallyResizable = true
            textView.autoresizingMask = [.width, .height]
            scrollView.hasHorizontalScroller = true
        }
        textView.sizeToFit()
        ruler.needsDisplay = true
    }

    // MARK: Highlighting

    private func scheduleHighlight() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(rehighlightNow), object: nil)
        let delay = textView.nsText.length < 200_000 ? 0.05 : 0.35
        perform(#selector(rehighlightNow), with: nil, afterDelay: delay, inModes: [.common])
    }

    @objc func rehighlightNow() {
        guard let storage = textView.textStorage, let lm = textView.layoutManager else { return }
        sniffLanguageIfNeeded()
        let ns = storage.mutableString as NSString
        let full = NSRange(location: 0, length: ns.length)
        let tooBig = ns.length > SyntaxHighlighter.maxLength
        let tokens = tooBig ? [] : SyntaxHighlighter.tokens(in: ns, language: language)

        // Font changes (bold/italic) only for Markdown; these live in the text storage.
        let needsFonts = language == .markdown && !tooBig
        if needsFonts || storageHasStyles {
            storage.beginEditing()
            storage.setAttributes(baseAttributes, range: full)
            if needsFonts, let base = baseAttributes[.font] as? NSFont {
                for t in tokens {
                    if let f = SyntaxHighlighter.font(for: t.kind, base: base) {
                        storage.addAttribute(.font, value: f, range: t.range)
                    }
                }
            }
            storage.endEditing()
            storageHasStyles = needsFonts
        }

        // Colors are temporary attributes: no relayout, fast even for multi-MB JSON.
        lm.removeTemporaryAttribute(.foregroundColor, forCharacterRange: full)
        for t in tokens {
            if let color = Theme.color(for: t.kind) {
                lm.addTemporaryAttribute(.foregroundColor, value: color, forCharacterRange: t.range)
            }
        }
    }

    /// Untitled, extension-less and .txt tabs pick a language from their content.
    private func sniffLanguageIfNeeded() {
        guard !languageLocked, language == .plain else { return }
        let ext = fileURL?.pathExtension.lowercased() ?? ""
        guard fileURL == nil || ["", "txt", "log", "out", "response"].contains(ext) else { return }
        if let detected = Language.sniff(textView.nsText) {
            language = detected
            textView.language = detected
            updateStatus()
        }
    }

    func setLanguage(_ lang: Language, lockedByUser: Bool) {
        if lockedByUser { languageLocked = true }
        guard lang != language else { return }
        language = lang
        textView.language = lang
        rehighlightNow()
        updateStatus()
        appDelegate?.sessionNeedsSave()
    }

    // MARK: Status

    func updateStatus() {
        let sel = textView.selectedRange()
        let starts = textView.lineStarts
        let line = textView.lineIndex(for: sel.location)
        let col = sel.location - starts[line] + 1
        var left = "Ln \(line + 1), Col \(col)"
        if sel.length > 0 {
            let endLine = textView.lineIndex(for: max(sel.location, NSMaxRange(sel) - 1))
            left += "    Sel \(sel.length.formatted())"
            if endLine > line { left += " (\(endLine - line + 1) lines)" }
        }
        statusLeft.stringValue = left
        statusRight.stringValue = "\(starts.count.formatted()) lines    \(textView.nsText.length.formatted()) chars    \(FileIO.name(of: encoding))    \(lineEndingName)"
        if languagePopup.indexOfSelectedItem != language.rawValue {
            languagePopup.selectItem(at: language.rawValue)
        }
    }

    // MARK: Delegates

    func undoManager(for view: NSTextView) -> UndoManager? { undo }

    func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions, range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else { return }
        textView.invalidateLineIndex()
        scheduleHighlight()
    }

    func textDidChange(_ notification: Notification) {
        if !isLoading {
            // An untitled tab that's been emptied again isn't worth a "save changes?" prompt.
            isDirty = !(fileURL == nil && textView.nsText.length == 0)
            editCount += 1
            appDelegate?.sessionNeedsSave()
        }
        updateStatus()
        ruler.refresh()
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        updateStatus()
        ruler.needsDisplay = true
    }

    /// Called by the host after this tab's view was put in the window.
    func didBecomeActive() {
        window?.makeFirstResponder(textView)
        if Settings.wordWrap { applyWrap(true) }
        ruler.refresh()
    }

    // MARK: Saving

    /// Asks whether to save this tab's changes. Returns true if it's OK to close the tab.
    func confirmClose() -> Bool {
        guard isDirty else { return true }
        host?.select(self)
        let alert = NSAlert()
        alert.messageText = "Save changes to “\(displayName)”?"
        alert.informativeText = "Your changes will be lost if you don’t save them."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Don’t Save")
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save()
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    @discardableResult
    func save() -> Bool {
        guard let url = fileURL else { return saveAs() }
        do {
            encoding = try FileIO.write(textView.string, to: url, encoding: encoding, hasBOM: hasBOM)
            isDirty = false
            updateStatus()
            appDelegate?.sessionNeedsSave()
            return true
        } catch {
            NSAlert(error: error).runModal()
            return false
        }
    }

    @discardableResult
    func saveAs() -> Bool {
        host?.select(self)
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        if let url = fileURL {
            panel.directoryURL = url.deletingLastPathComponent()
            panel.nameFieldStringValue = url.lastPathComponent
        } else {
            panel.nameFieldStringValue = "Untitled.\(language.defaultExtension)"
        }
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        fileURL = url
        let detected = Language.detect(for: url)
        if !languageLocked && detected != .plain { setLanguage(detected, lockedByUser: false) }
        Settings.addRecent(url)
        let ok = save()
        host?.tabDidChange(self)
        return ok
    }

    func reloadFromDisk() {
        guard let url = fileURL else { NSSound.beep(); return }
        if isDirty {
            let alert = NSAlert()
            alert.messageText = "Reload “\(displayName)” from disk?"
            alert.informativeText = "Your unsaved changes will be lost."
            alert.addButton(withTitle: "Reload")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        do {
            let locked = languageLocked, lang = language
            load(url: url, file: try FileIO.read(url))
            if locked { setLanguage(lang, lockedByUser: true) }
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    // MARK: Session

    /// Describes this tab for the session file, writing its unsaved text to a backup if needed.
    /// Returns nil for an empty untitled tab (nothing worth restoring).
    func makeSessionEntry() -> SessionEntry? {
        let text = textView.string
        if fileURL == nil && text.isEmpty { return nil }
        var backup: String? = nil
        if isDirty || fileURL == nil {
            if editCount != backedUpEditCount || !SessionStore.backupExists(backupName) {
                do {
                    try SessionStore.writeBackup(text, name: backupName)
                    backedUpEditCount = editCount
                } catch {
                    NSLog("TextEdit++: couldn't back up \(displayName): \(error)")
                }
            }
            if SessionStore.backupExists(backupName) { backup = backupName }
        }
        return SessionEntry(path: fileURL?.path,
                            untitledNumber: untitledNumber,
                            backupFile: backup,
                            language: language.rawValue,
                            languageLocked: languageLocked,
                            caret: textView.selectedRange().location,
                            encoding: encoding.rawValue,
                            hasBOM: hasBOM)
    }

    /// Restores a tab that had unsaved changes (untitled, or a file edited but not saved).
    func restoreUnsaved(url: URL?, text: String, entry: SessionEntry) {
        isLoading = true
        fileURL = url
        encoding = String.Encoding(rawValue: entry.encoding)
        hasBOM = entry.hasBOM
        lineEndingName = text.contains("\r\n") ? "Windows (CR LF)" : "Unix (LF)"
        textView.string = text
        isLoading = false
        undo.removeAllActions()
        isDirty = true
        if let name = entry.backupFile { backupName = name }
        backedUpEditCount = editCount      // the backup on disk already matches
        applySessionState(entry)
    }

    /// Restores language choice and cursor position.
    func applySessionState(_ entry: SessionEntry) {
        languageLocked = entry.languageLocked
        if let lang = Language(rawValue: entry.language) {
            language = lang
            textView.language = lang
        }
        textView.invalidateLineIndex()
        applyTypography()
        updateStatus()
        ruler.refresh()
        let loc = min(max(entry.caret, 0), textView.nsText.length)
        textView.setSelectedRange(NSRange(location: loc, length: 0))
        textView.scrollRangeToVisible(NSRange(location: loc, length: 0))
    }

    // MARK: Actions (forwarded from the main window's menu handlers)

    @objc private func languagePopupChanged(_ sender: NSPopUpButton) {
        if let lang = Language(rawValue: sender.indexOfSelectedItem) { setLanguage(lang, lockedByUser: true) }
        window?.makeFirstResponder(textView)
    }

    func goToLine() {
        guard let window = window else { return }
        let alert = NSAlert()
        alert.messageText = "Go to Line"
        alert.informativeText = "Line number (1–\(textView.lineStarts.count.formatted())), optionally followed by :column."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = "e.g. 42 or 42:7"
        alert.accessoryView = field
        alert.addButton(withTitle: "Go")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            let parts = field.stringValue.split(separator: ":").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard let line = parts.first else { NSSound.beep(); return }
            self?.jump(toLine: line, column: parts.count > 1 ? parts[1] : 1)
        }
    }

    func jump(toLine line: Int, column: Int) {
        let starts = textView.lineStarts
        let li = min(max(line, 1), starts.count) - 1
        let lineStart = starts[li]
        let lineEnd = li + 1 < starts.count ? starts[li + 1] - 1 : textView.nsText.length
        jump(toOffset: min(lineStart + max(column, 1) - 1, max(lineStart, lineEnd)))
    }

    func jump(toOffset offset: Int) {
        let loc = min(max(offset, 0), textView.nsText.length)
        window?.makeFirstResponder(textView)
        textView.setSelectedRange(NSRange(location: loc, length: 0))
        textView.scrollRangeToVisible(NSRange(location: loc, length: 0))
        let lineRange = textView.nsText.lineRange(for: NSRange(location: loc, length: 0))
        if lineRange.length > 0 { textView.showFindIndicator(for: lineRange) }
    }

    // MARK: JSON tools

    private var jsonTargetRange: NSRange {
        let sel = textView.selectedRange()
        return sel.length > 0 ? sel : NSRange(location: 0, length: textView.nsText.length)
    }

    func transformJSON(minify: Bool) {
        guard let window = window else { return }
        let range = jsonTargetRange
        let isWholeDocument = range.length == textView.nsText.length
        let source = textView.nsText.substring(with: range)
        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { NSSound.beep(); return }

        let apply: () -> Void = { [weak self] in
            guard let self = self else { return }
            let result = minify ? JSONTools.minify(source) : JSONTools.format(source, indent: Settings.indentUnit)
            self.textView.insertText(result, replacementRange: range)
            if isWholeDocument {
                self.textView.setSelectedRange(NSRange(location: 0, length: 0))
                self.textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
                if self.language == .plain { self.setLanguage(.json, lockedByUser: false) }
            } else {
                self.textView.setSelectedRange(NSRange(location: range.location, length: (result as NSString).length))
            }
        }

        switch JSONTools.validate(source) {
        case .valid, .validJSON5:
            apply()
        case .invalid(let message, let offset):
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "This isn’t valid JSON"
            alert.informativeText = message
            alert.addButton(withTitle: offset != nil ? "Go to Error" : "OK")
            alert.addButton(withTitle: minify ? "Minify Anyway" : "Format Anyway")
            alert.addButton(withTitle: "Cancel")
            alert.beginSheetModal(for: window) { [weak self] response in
                if response == .alertFirstButtonReturn, let offset = offset {
                    self?.jump(toOffset: range.location + offset)
                } else if response == .alertSecondButtonReturn {
                    apply()
                }
            }
        }
    }

    func validateJSON() {
        guard let window = window else { return }
        let range = jsonTargetRange
        let source = textView.nsText.substring(with: range)
        let alert = NSAlert()
        var offset: Int?
        switch JSONTools.validate(source) {
        case .valid:
            alert.messageText = "Valid JSON ✓"
            alert.informativeText = range.length == textView.nsText.length ? "The whole document is valid JSON." : "The selection is valid JSON."
        case .validJSON5:
            alert.messageText = "Valid JSON5 / JSONC"
            alert.informativeText = "It parses with comments, trailing commas or unquoted keys allowed, but it is not strict JSON."
        case .invalid(let message, let off):
            alert.alertStyle = .warning
            alert.messageText = "Invalid JSON"
            alert.informativeText = message
            offset = off
        }
        alert.addButton(withTitle: "OK")
        if offset != nil { alert.addButton(withTitle: "Go to Error") }
        alert.beginSheetModal(for: window) { [weak self] response in
            if response == .alertSecondButtonReturn, let offset = offset {
                self?.jump(toOffset: range.location + offset)
            }
        }
    }

    func teardown() {
        NSObject.cancelPreviousPerformRequests(withTarget: self)
    }
}
