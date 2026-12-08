import AppKit

/// Notepad++-style tab strip: every tab has an × (even a lone tab), unsaved tabs show a dot,
/// tabs can be dragged to reorder, middle-clicked to close, and right-clicked for a menu.
final class TabBarView: NSView, NSViewToolTipOwner {
    struct Item {
        var title: String
        var dirty: Bool
        var toolTip: String
    }

    var items: [Item] = [] { didSet { relayout() } }
    var selectedIndex = -1 { didSet { needsDisplay = true } }

    var onSelect: ((Int) -> Void)?
    var onClose: ((Int) -> Void)?
    var onNew: (() -> Void)?
    var onMove: ((Int, Int) -> Void)?
    var menuProvider: ((Int) -> NSMenu?)?

    static let height: CGFloat = 32

    private var tabRects: [NSRect] = []
    private var closeRects: [NSRect] = []
    private var plusRect = NSRect.zero
    private var hoverIndex: Int?
    private var hoverClose: Int?
    private var hoverPlus = false
    private var pressedClose: Int?
    private var dragIndex: Int?
    private var dragStartX: CGFloat = 0
    private var dragOffset: CGFloat = 0
    private var trackingArea: NSTrackingArea?

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        relayout()
    }

    // MARK: Layout

    private func relayout() {
        let plusSize: CGFloat = 24
        let available = max(0, bounds.width - plusSize - 16)
        let n = items.count
        let width: CGFloat = n > 0 ? min(220, max(56, floor(available / CGFloat(n)))) : 0
        tabRects = []
        closeRects = []
        var x: CGFloat = 0
        for _ in 0..<n {
            let r = NSRect(x: x, y: 0, width: width, height: bounds.height - 1)
            tabRects.append(r)
            closeRects.append(NSRect(x: r.maxX - 24, y: r.midY - 8, width: 16, height: 16))
            x += width
        }
        plusRect = NSRect(x: x + 6, y: (bounds.height - plusSize) / 2, width: plusSize, height: plusSize)

        removeAllToolTips()
        for r in tabRects { addToolTip(r, owner: self, userData: nil) }
        needsDisplay = true
    }

    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        guard let i = index(at: point), items.indices.contains(i) else { return "" }
        return items[i].toolTip
    }

    private func index(at p: NSPoint) -> Int? {
        tabRects.firstIndex { $0.contains(p) }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSBezierPath(rect: bounds).addClip()
        Theme.tabBarBackground.setFill()
        bounds.fill()

        for (i, item) in items.enumerated() where i != dragIndex || dragOffset == 0 {
            drawTab(i, item, offset: 0)
        }
        // Draw the tab being dragged last so it floats above the others.
        if let d = dragIndex, dragOffset != 0, items.indices.contains(d) {
            drawTab(d, items[d], offset: dragOffset)
        }

        // Bottom border (the selected tab "opens" into the editor below it).
        Theme.gutterBorder.setFill()
        NSRect(x: 0, y: bounds.maxY - 1, width: bounds.width, height: 1).fill()
        if items.indices.contains(selectedIndex) {
            let r = tabRects[selectedIndex].offsetBy(dx: selectedIndex == dragIndex ? dragOffset : 0, dy: 0)
            Theme.background.setFill()
            NSRect(x: r.minX + 1, y: bounds.maxY - 1, width: r.width - 1, height: 1).fill()
        }

        // "+" button
        if hoverPlus {
            Theme.tabHover.setFill()
            NSBezierPath(roundedRect: plusRect, xRadius: 5, yRadius: 5).fill()
        }
        let plus = NSBezierPath()
        plus.lineWidth = 1.5
        plus.lineCapStyle = .round
        plus.move(to: NSPoint(x: plusRect.midX - 5, y: plusRect.midY))
        plus.line(to: NSPoint(x: plusRect.midX + 5, y: plusRect.midY))
        plus.move(to: NSPoint(x: plusRect.midX, y: plusRect.midY - 5))
        plus.line(to: NSPoint(x: plusRect.midX, y: plusRect.midY + 5))
        NSColor.secondaryLabelColor.setStroke()
        plus.stroke()
    }

    private func drawTab(_ i: Int, _ item: Item, offset: CGFloat) {
        let r = tabRects[i].offsetBy(dx: offset, dy: 0)
        let close = closeRects[i].offsetBy(dx: offset, dy: 0)
        let selected = i == selectedIndex

        if selected {
            Theme.background.setFill()
            r.fill()
            NSColor.controlAccentColor.setFill()
            NSRect(x: r.minX, y: r.minY, width: r.width, height: 2).fill()
        } else if hoverIndex == i || offset != 0 {
            Theme.tabHover.setFill()
            r.fill()
        }
        // Separator on the right edge
        Theme.gutterBorder.setFill()
        NSRect(x: r.maxX - 1, y: r.minY + (selected ? 0 : 7), width: 1, height: r.height - (selected ? 0 : 14)).fill()

        // Title (with a dot for unsaved changes)
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byTruncatingMiddle
        let title = NSMutableAttributedString()
        if item.dirty {
            title.append(NSAttributedString(string: "● ", attributes: [
                .font: NSFont.systemFont(ofSize: 10),
                .foregroundColor: NSColor.controlAccentColor,
            ]))
        }
        title.append(NSAttributedString(string: item.title, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: selected ? .medium : .regular),
            .foregroundColor: selected ? NSColor.labelColor : NSColor.secondaryLabelColor,
        ]))
        title.addAttribute(.paragraphStyle, value: para, range: NSRange(location: 0, length: title.length))
        let textHeight = title.size().height
        let textRect = NSRect(x: r.minX + 12, y: r.midY - textHeight / 2,
                              width: max(0, close.minX - r.minX - 16), height: textHeight)
        title.draw(with: textRect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])

        // Close ×
        if hoverClose == i {
            Theme.tabCloseHover.setFill()
            NSBezierPath(roundedRect: close, xRadius: 4, yRadius: 4).fill()
        }
        let x = NSBezierPath()
        x.lineWidth = 1.3
        x.lineCapStyle = .round
        let inset: CGFloat = 4.5
        x.move(to: NSPoint(x: close.minX + inset, y: close.minY + inset))
        x.line(to: NSPoint(x: close.maxX - inset, y: close.maxY - inset))
        x.move(to: NSPoint(x: close.maxX - inset, y: close.minY + inset))
        x.line(to: NSPoint(x: close.minX + inset, y: close.maxY - inset))
        (hoverClose == i || selected ? NSColor.labelColor : NSColor.tertiaryLabelColor).setStroke()
        x.stroke()
    }

    // MARK: Mouse

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = trackingArea { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(t)
        trackingArea = t
    }

    override func mouseMoved(with event: NSEvent) {
        updateHover(convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        hoverIndex = nil
        hoverClose = nil
        hoverPlus = false
        needsDisplay = true
    }

    private func updateHover(_ p: NSPoint) {
        let i = index(at: p)
        let c = i.flatMap { closeRects[$0].contains(p) ? $0 : nil }
        let plus = plusRect.contains(p)
        if i != hoverIndex || c != hoverClose || plus != hoverPlus {
            hoverIndex = i
            hoverClose = c
            hoverPlus = plus
            needsDisplay = true
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if plusRect.contains(p) { onNew?(); return }
        guard let i = index(at: p) else {
            if event.clickCount == 2 { onNew?() }    // double-click empty space = new tab
            return
        }
        if closeRects[i].contains(p) {
            pressedClose = i
            return
        }
        onSelect?(i)
        dragIndex = i
        dragStartX = p.x
        dragOffset = 0
    }

    override func mouseDragged(with event: NSEvent) {
        guard let d = dragIndex, items.indices.contains(d) else { return }
        let p = convert(event.locationInWindow, from: nil)
        dragOffset = p.x - dragStartX
        let center = tabRects[d].midX + dragOffset
        if let target = tabRects.firstIndex(where: { $0.minX <= center && center < $0.maxX }), target != d {
            let shift = tabRects[target].minX - tabRects[d].minX
            onMove?(d, target)
            dragIndex = target
            dragStartX += shift
            dragOffset = p.x - dragStartX
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let c = pressedClose, closeRects.indices.contains(c), closeRects[c].contains(p) {
            onClose?(c)
        }
        pressedClose = nil
        dragIndex = nil
        dragOffset = 0
        updateHover(p)
        needsDisplay = true
    }

    override func otherMouseUp(with event: NSEvent) {
        // Middle-click closes a tab.
        if event.buttonNumber == 2, let i = index(at: convert(event.locationInWindow, from: nil)) {
            onClose?(i)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let i = index(at: convert(event.locationInWindow, from: nil)) else { return nil }
        return menuProvider?(i)
    }
}
