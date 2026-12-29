import AppKit

@MainActor
final class GridTableView: NSTableView {
    weak var grid: GridViewController?
    private func dataClip(_ rect: NSRect) -> NSRect {
        guard numberOfRows > 0 else { return .zero }
        return rect.intersection(NSRect(x: 0, y: 0, width: bounds.width, height: self.rect(ofRow: numberOfRows - 1).maxY))
    }
    override func drawGrid(inClipRect clipRect: NSRect) {
        let area = dataClip(clipRect)
        guard !area.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        area.clip()
        super.drawGrid(inClipRect: area)
        NSGraphicsContext.restoreGraphicsState()
    }
    override func drawBackground(inClipRect clipRect: NSRect) {
        backgroundColor.setFill()
        clipRect.fill()
        let area = dataClip(clipRect)
        guard !area.isEmpty else { return }
        NSGraphicsContext.saveGraphicsState()
        area.clip()
        defer { NSGraphicsContext.restoreGraphicsState() }
        super.drawBackground(inClipRect: area)
        let pixel: CGFloat = 1 / (window?.backingScaleFactor ?? 2)
        gridColor.setFill()
        for index in columnIndexes(in: area) {
            let rect = rect(ofColumn: index)
            if rect.width > 0 && index < numberOfColumns - 1 {
                NSRect(x: rect.maxX - pixel, y: area.minY, width: pixel, height: area.height).fill()
            }
        }
        guard let grid, !grid.wholeColumnIDs.isEmpty else { return }
        NSColor.controlAccentColor.withAlphaComponent(0.18).setFill()
        for c in grid.wholeColumns where c + 1 < numberOfColumns {
            rect(ofColumn: c + 1).intersection(clipRect).fill()
        }
    }
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let r = row(at: p), c = column(at: p)
        if let grid, r >= 0, c > 0 && !event.modifierFlags.contains(.command) && !event.modifierFlags.contains(.shift) {
            if grid.hasActiveEditor && grid.editingViewRow == r && grid.editingColumn == c - 1 {
                super.mouseDown(with: event)
                return
            }
            guard window?.makeFirstResponder(self) == true else { return }
            grid.focus(row: r, column: c - 1)
            if event.clickCount == 2 { grid.beginEditing() }
            return
        }
        grid?.focusColumn = nil
        grid?.wholeColumnIDs.removeAll()
        super.mouseDown(with: event)
        grid?.selectionChanged()
    }
    override func keyDown(with event: NSEvent) {
        guard let grid else { super.keyDown(with: event); return }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if !flags.contains(.command), !flags.contains(.control), !flags.contains(.option) {
            switch event.keyCode {
            case 36,76: grid.beginEditing(); return
            case 48: grid.step(horizontal: flags.contains(.shift) ? -1 : 1, vertical: 0, wrap: true); return
            case 51,117: grid.deleteSelection(nil); return
            case 53: grid.clearSearch(nil); return
            case 123,124,125,126:
                if flags.contains(.shift) { break }
                let dx = event.keyCode == 123 ? -1 : event.keyCode == 124 ? 1 : 0
                let dy = event.keyCode == 126 ? -1 : event.keyCode == 125 ? 1 : 0
                grid.step(horizontal: dx, vertical: dy)
                return
            default: break
            }
            if let ch = event.characters?.unicodeScalars.first, ch.value >= 32, !(0xF700...0xF8FF).contains(ch.value), !flags.contains(.function) {
                grid.beginEditing(replacingWith: event)
                return
            }
        }
        super.keyDown(with: event)
    }
    override func selectAll(_ sender: Any?) {
        grid?.focusColumn = nil
        if numberOfRows > 0 { selectRowIndexes(IndexSet(integersIn: 0..<numberOfRows), byExtendingSelection: false) }
        grid?.selectionChanged()
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        let p = convert(event.locationInWindow, from: nil)
        let r = row(at: p), c = column(at: p)
        if r >= 0 && !(selectedRowIndexes.contains(r) && selectedRowIndexes.count > 1) {
            if c > 0 { grid?.focus(row: r, column: c - 1) }
            else { grid?.focusColumn = nil; selectRowIndexes(IndexSet(integer: r), byExtendingSelection: false); grid?.selectionChanged() }
        }
        return grid?.contextMenu(header: false)
    }
}

@MainActor
final class GridHeaderView: NSTableHeaderView {
    weak var grid: GridViewController?
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let grid else { return }
        var columns = grid.wholeColumns
        if let cell = grid.currentCell { columns.insert(cell.column) }
        for column in columns where column + 1 < grid.tableView.numberOfColumns {
            let rect = headerRect(ofColumn: column + 1)
            NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
            rect.fill()
            NSColor.controlAccentColor.setFill()
            NSRect(x: rect.minX, y: isFlipped ? rect.maxY - 2 : rect.minY, width: rect.width, height: 2).fill()
        }
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        let p = convert(event.locationInWindow, from: nil)
        let index = column(at: p)
        guard index > 0 else { return nil }
        if grid?.wholeColumns.contains(index - 1) == false { grid?.selectColumn(index - 1) }
        grid?.selectionChanged()
        return grid?.contextMenu(header: true)
    }
}

@MainActor
final class GridRow: NSTableRowView {
    weak var grid: GridViewController?
    override var interiorBackgroundStyle: NSView.BackgroundStyle {
        get { grid?.focusColumn != nil ? .normal : super.interiorBackgroundStyle }
    }
    override func drawSelection(in dirtyRect: NSRect) {
        guard let grid, let col = grid.focusColumn, grid.tableView.numberOfSelectedRows == 1,
              grid.wholeColumnIDs.count == 0, col + 1 < grid.tableView.numberOfColumns else {
            super.drawSelection(in: dirtyRect)
            return
        }
        NSColor.controlAccentColor.withAlphaComponent(0.055).setFill()
        bounds.fill()
        var rect = grid.tableView.rect(ofColumn: col + 1)
        rect.origin.y = 0
        rect.size.height = bounds.height
        let selected = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4)
        NSColor.controlAccentColor.withAlphaComponent(0.10).setFill()
        selected.fill()
        (isEmphasized ? NSColor.controlAccentColor : NSColor.secondaryLabelColor).setStroke()
        selected.lineWidth = 1.7
        selected.stroke()
    }
}

@MainActor
final class CellField: NSTextField {
    var rowID: UUID?
    var columnID: UUID?
    override func textDidBeginEditing(_ notification: Notification) {
        super.textDidBeginEditing(notification)
        if let editor = currentEditor() as? NSTextView {
            editor.isAutomaticQuoteSubstitutionEnabled = false
            editor.isAutomaticDashSubstitutionEnabled = false
            editor.isAutomaticTextReplacementEnabled = false
            editor.isAutomaticSpellingCorrectionEnabled = false
            editor.isContinuousSpellCheckingEnabled = false
            editor.isAutomaticLinkDetectionEnabled = false
            editor.isAutomaticDataDetectionEnabled = false
        }
    }
}

@MainActor
final class GridCell: NSTableCellView {
    let field = CellField()
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.isEditable = false
        field.isSelectable = false
        field.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.translatesAutoresizingMaskIntoConstraints = false
        textField = field
        addSubview(field)
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            field.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }
    required init?(coder: NSCoder) { fatalError() }
}

@MainActor
final class HintView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        let found = super.hitTest(point)
        return found is NSButton ? found : nil
    }
}
