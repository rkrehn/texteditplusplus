import AppKit

/// Line-number gutter. Clicking a number selects that line.
final class LineNumberRulerView: NSRulerView {
    private weak var editor: EditorTextView?
    private var labelFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
    private var digitWidth: CGFloat = 7

    init(textView: EditorTextView, scrollView: NSScrollView) {
        editor = textView
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = textView
        reservedThicknessForMarkers = 0
        reservedThicknessForAccessoryView = 0
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(contentScrolled(_:)),
                                               name: NSView.boundsDidChangeNotification,
                                               object: scrollView.contentView)
        updateFont(size: 13)
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    func updateFont(size: CGFloat) {
        labelFont = NSFont.monospacedDigitSystemFont(ofSize: max(9, size - 2), weight: .regular)
        digitWidth = ("8" as NSString).size(withAttributes: [.font: labelFont]).width
        refresh()
    }

    func refresh() {
        guard let tv = editor else { return }
        let digits = max(3, String(tv.lineStarts.count).count)
        let width = ceil(CGFloat(digits) * digitWidth + 22)
        if abs(ruleThickness - width) > 0.5 { ruleThickness = width }
        needsDisplay = true
    }

    @objc private func contentScrolled(_ note: Notification) {
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        // macOS 14+ no longer clips views to their bounds by default, and dirtyRect can extend
        // past the gutter. Only ever paint inside our own bounds, or we cover the text.
        let rect = dirtyRect.intersection(bounds)
        guard !rect.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: bounds).addClip()
        Theme.gutterBackground.setFill()
        rect.fill()
        Theme.gutterBorder.setFill()
        NSRect(x: bounds.maxX - 1, y: rect.minY, width: 1, height: rect.height).fill()
        drawHashMarksAndLabels(in: rect)
        NSGraphicsContext.restoreGraphicsState()
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let tv = editor, let lm = tv.layoutManager, let tc = tv.textContainer else { return }
        let len = tv.nsText.length
        let starts = tv.lineStarts
        let origin = tv.textContainerOrigin
        let visible = tv.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
        let glyphRange = lm.glyphRange(forBoundingRect: visible, in: tc)
        let charRange = lm.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
        let caretLine = tv.lineIndex(for: tv.selectedRange().location)

        let normal: [NSAttributedString.Key: Any] = [.font: labelFont, .foregroundColor: Theme.gutterText]
        let current: [NSAttributedString.Key: Any] = [.font: labelFont, .foregroundColor: Theme.gutterCurrent]

        var idx = tv.lineIndex(for: charRange.location)
        while idx < starts.count {
            let start = starts[idx]
            if start > NSMaxRange(charRange) { break }
            let frag: NSRect
            if start >= len {
                guard lm.extraLineFragmentTextContainer != nil else { break }
                frag = lm.extraLineFragmentRect
            } else {
                frag = lm.lineFragmentRect(forGlyphAt: lm.glyphIndexForCharacter(at: start), effectiveRange: nil)
            }
            let p = convert(NSPoint(x: 0, y: frag.minY + origin.y), from: tv)
            let label = String(idx + 1) as NSString
            let attrs = idx == caretLine ? current : normal
            let size = label.size(withAttributes: attrs)
            let y = p.y + (frag.height - size.height) / 2
            if y + size.height >= rect.minY - 2 && y <= rect.maxY + 2 {
                label.draw(at: NSPoint(x: ruleThickness - size.width - 10, y: y), withAttributes: attrs)
            }
            idx += 1
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard let tv = editor, let lm = tv.layoutManager, let tc = tv.textContainer else { return }
        let p = tv.convert(event.locationInWindow, from: nil)
        let point = NSPoint(x: 0, y: p.y - tv.textContainerOrigin.y)
        let ci = lm.characterIndex(for: point, in: tc, fractionOfDistanceBetweenInsertionPoints: nil)
        let lr = tv.nsText.lineRange(for: NSRange(location: min(ci, tv.nsText.length), length: 0))
        tv.window?.makeFirstResponder(tv)
        tv.setSelectedRange(lr)
    }
}
