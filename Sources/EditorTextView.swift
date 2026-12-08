import AppKit

/// NSTextView with editor behaviors: auto-indent, block indent/outdent, line comments,
/// duplicate line, current-line highlight, a cached line index, and file drops that open tabs.
final class EditorTextView: NSTextView {
    var language: Language = .plain
    var tabWidth = 4
    var useSpaces = true
    var highlightCurrentLine = true
    var onOpenFiles: (([URL]) -> Void)?

    var indentUnit: String { useSpaces ? String(repeating: " ", count: tabWidth) : "\t" }

    /// The live backing string (no copy).
    var nsText: NSString {
        if let s = textStorage?.mutableString { return s }
        return NSString()
    }

    // MARK: Line index

    private var cachedLineStarts: [Int]?

    /// UTF-16 offsets where each line begins. Always contains at least [0].
    var lineStarts: [Int] {
        if let cached = cachedLineStarts { return cached }
        let ns = nsText
        let n = ns.length
        var starts = [0]
        if n > 0 {
            var buf = [unichar](repeating: 0, count: n)
            ns.getCharacters(&buf, range: NSRange(location: 0, length: n))
            for i in 0..<n where buf[i] == 0x0A { starts.append(i + 1) }
        }
        cachedLineStarts = starts
        return starts
    }

    func invalidateLineIndex() { cachedLineStarts = nil }

    /// Zero-based line index containing `location`.
    func lineIndex(for location: Int) -> Int {
        let s = lineStarts
        var lo = 0, hi = s.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if s[mid] <= location { lo = mid } else { hi = mid - 1 }
        }
        return lo
    }

    // MARK: Current line highlight

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard highlightCurrentLine,
              selectedRange().length == 0,
              let lm = layoutManager else { return }
        let loc = selectedRange().location
        let len = nsText.length
        var lineRect: NSRect
        if len == 0 || (loc >= len && lm.extraLineFragmentTextContainer != nil) {
            lineRect = lm.extraLineFragmentRect
        } else {
            let glyph = lm.glyphIndexForCharacter(at: min(loc, len - 1))
            lineRect = lm.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        }
        guard lineRect.height > 0 else { return }
        lineRect.origin.y += textContainerOrigin.y
        lineRect.origin.x = 0
        lineRect.size.width = bounds.width
        Theme.currentLine.setFill()
        lineRect.intersection(rect).intersection(bounds).fill()
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting stillSelectingFlag: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        if highlightCurrentLine { setNeedsDisplay(visibleRect) }
    }

    // MARK: Typing behaviors

    override func insertNewline(_ sender: Any?) {
        let ns = nsText
        let sel = selectedRange()
        let lineRange = ns.lineRange(for: NSRange(location: sel.location, length: 0))
        let beforeCaret = ns.substring(with: NSRange(location: lineRange.location, length: sel.location - lineRange.location))
        let indent = String(beforeCaret.prefix { $0 == " " || $0 == "\t" })

        var insertion = "\n" + indent
        var caretOffset = (insertion as NSString).length

        let trimmedBefore = beforeCaret.trimmingCharacters(in: .whitespaces)
        if language == .python && trimmedBefore.hasSuffix(":") {
            insertion += indentUnit
            caretOffset = (insertion as NSString).length
        } else if language.usesBraces,
           let last = trimmedBefore.last,
           "{[(".contains(last) {
            insertion += indentUnit
            caretOffset = (insertion as NSString).length
            let after = NSMaxRange(sel)
            if after < ns.length {
                let next = ns.character(at: after)
                if next == 0x7D || next == 0x5D || next == 0x29 {   // } ] )
                    insertion += "\n" + indent
                }
            }
        }
        insertText(insertion, replacementRange: sel)
        setSelectedRange(NSRange(location: sel.location + caretOffset, length: 0))
        scrollRangeToVisible(selectedRange())
    }

    override func insertTab(_ sender: Any?) {
        let sel = selectedRange()
        if sel.length > 0 && nsText.substring(with: sel).contains("\n") {
            shiftLines(right: true)
        } else {
            insertText(indentUnit, replacementRange: sel)
        }
    }

    override func insertBacktab(_ sender: Any?) {
        shiftLines(right: false)
    }

    // MARK: Line operations (menu actions)

    @objc func shiftRight(_ sender: Any?) { shiftLines(right: true) }
    @objc func shiftLeft(_ sender: Any?) { shiftLines(right: false) }

    @objc func duplicateLine(_ sender: Any?) {
        let (lr, lines, trailing) = selectedLineBlock()
        let block = lines.joined(separator: "\n")
        let sel = selectedRange()
        let insertAt = NSMaxRange(lr)
        let insertion = trailing ? block + "\n" : "\n" + block
        insertText(insertion, replacementRange: NSRange(location: insertAt, length: 0))
        let shift = (block as NSString).length + 1
        setSelectedRange(NSRange(location: sel.location + shift, length: sel.length))
    }

    @objc func toggleLineComment(_ sender: Any?) {
        guard let style = language.commentStyle else { NSSound.beep(); return }
        let open: String, close: String
        switch style {
        case .line(let p): open = p; close = ""
        case .block(let o, let c): open = o; close = c
        }
        let (lr, lines, trailing) = selectedLineBlock()
        func isBlank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let nonEmpty = lines.filter { !isBlank($0) }
        guard !nonEmpty.isEmpty else { return }
        let allCommented = nonEmpty.allSatisfy { line in
            let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.hasPrefix(open) && (close.isEmpty || t.hasSuffix(close))
        }
        let minIndent = nonEmpty.map { line in line.prefix { $0 == " " || $0 == "\t" }.count }.min() ?? 0

        let newLines: [String] = lines.map { line in
            if isBlank(line) { return line }
            var body = line
            var cr = ""
            if body.hasSuffix("\r") { body.removeLast(); cr = "\r" }
            if allCommented {
                guard let r = body.range(of: open) else { return line }
                var end = r.upperBound
                if end < body.endIndex && body[end] == " " { end = body.index(after: end) }
                body.removeSubrange(r.lowerBound..<end)
                if !close.isEmpty, let rc = body.range(of: close, options: .backwards) {
                    var s = rc.lowerBound
                    if s > body.startIndex && body[body.index(before: s)] == " " { s = body.index(before: s) }
                    body.removeSubrange(s..<rc.upperBound)
                }
                return body + cr
            } else {
                let idx = body.index(body.startIndex, offsetBy: min(minIndent, body.count))
                var result = String(body[..<idx]) + open + " " + String(body[idx...])
                if !close.isEmpty { result += " " + close }
                return result + cr
            }
        }
        replaceLineBlock(lr, newLines, trailing)
    }

    private func shiftLines(right: Bool) {
        let (lr, lines, trailing) = selectedLineBlock()
        let unit = indentUnit
        let newLines: [String] = lines.map { line in
            if right {
                return line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? line : unit + line
            }
            if line.hasPrefix("\t") { return String(line.dropFirst()) }
            let spaces = line.prefix { $0 == " " }.count
            return String(line.dropFirst(min(spaces, tabWidth)))
        }
        replaceLineBlock(lr, newLines, trailing)
    }

    /// The full lines touched by the selection.
    private func selectedLineBlock() -> (NSRange, [String], Bool) {
        let ns = nsText
        let sel = selectedRange()
        let endLoc = sel.length > 0 ? NSMaxRange(sel) - 1 : sel.location
        let first = ns.lineRange(for: NSRange(location: sel.location, length: 0))
        let last = ns.lineRange(for: NSRange(location: min(endLoc, ns.length), length: 0))
        let lr = NSUnionRange(first, last)
        let block = ns.substring(with: lr)
        var lines = block.components(separatedBy: "\n")
        let trailing = block.hasSuffix("\n")
        if trailing { lines.removeLast() }
        return (lr, lines, trailing)
    }

    private func replaceLineBlock(_ lr: NSRange, _ lines: [String], _ trailing: Bool) {
        let newBlock = lines.joined(separator: "\n") + (trailing ? "\n" : "")
        insertText(newBlock, replacementRange: lr)
        let len = (newBlock as NSString).length - (trailing ? 1 : 0)
        setSelectedRange(NSRange(location: lr.location, length: max(0, len)))
    }

    override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(toggleLineComment(_:)) {
            return language.commentStyle != nil
        }
        return super.validateMenuItem(menuItem)
    }

    // MARK: Dropping files opens them as tabs

    override var acceptableDragTypes: [NSPasteboard.PasteboardType] {
        var types = super.acceptableDragTypes
        if !types.contains(.fileURL) { types.append(.fileURL) }
        return types
    }

    private func fileURLs(from info: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        return (info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL]) ?? []
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileURLs(from: sender).isEmpty ? super.draggingEntered(sender) : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        fileURLs(from: sender).isEmpty ? super.draggingUpdated(sender) : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = fileURLs(from: sender)
        if !urls.isEmpty, let open = onOpenFiles {
            open(urls)
            return true
        }
        return super.performDragOperation(sender)
    }
}
