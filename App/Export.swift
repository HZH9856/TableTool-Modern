import AppKit
import CSVCore
import UniformTypeIdentifiers

@MainActor
final class ExportPanel: NSObject {
    let fields = FormatFields()
    let panel = NSSavePanel()
    let newlines = NSPopUpButton()
    let quoteStyle = NSPopUpButton()
    let bom = NSButton(checkboxWithTitle: tr("Write byte order mark (BOM)"), target: nil, action: nil)
    let trailing = NSButton(checkboxWithTitle: tr("End file with a newline"), target: nil, action: nil)
    let filtered = NSButton(checkboxWithTitle: tr("Export only matching rows"), target: nil, action: nil)
    let delimiters: [CSVLineEnding] = [.lf,.crlf,.cr]
    let styles: [CSVQuoteStyle] = [.preserve,.minimal,.all]
    let excel = NSButton(title: tr("Excel Preset"), target: nil, action: nil)
    let source: CSVConfiguration
    let filterText: String
    init(_ doc: CSVDocument) {
        source = doc.configuration
        filterText = doc.gridController?.searchItem.searchField.stringValue ?? ""
        super.init()
        fields.load(source)
        newlines.addItems(withTitles: ["LF  ·  macOS / Unix","CRLF  ·  Windows", "CR  ·  Classic Mac"])
        newlines.selectItem(at: delimiters.firstIndex(of: doc.serialization.lineEnding) ?? 0)
        quoteStyle.addItems(withTitles: [tr("Keep Original Quotes"), tr("Quote When Needed"), tr("Quote All Fields")])
        bom.state = doc.serialization.hasByteOrderMark ? .on : .off
        trailing.state = doc.serialization.hasFinalLineEnding ? .on : .off
        filtered.isHidden = filterText.isEmpty
        if let grid = doc.gridController, grid.query == filterText, grid.filterWorker == nil {
            filtered.isEnabled = grid.visibleCount > 0
        }
        for button in fields.controls { button.target = self; button.action = #selector(changed(_:)) }
        excel.bezelStyle = .rounded
        excel.target = self
        excel.action = #selector(useExcel(_:))
        excel.toolTip = tr("UTF-8 with BOM, comma separator and Windows line endings")
        var lines = [[NSView]]()
        for (i, control) in fields.controls.enumerated() {
            lines.append([label(fields.titles[i], color: .secondaryLabelColor),control])
        }
        lines += [[label(tr("Quoting"), color: .secondaryLabelColor),quoteStyle],
                  [label(tr("Line ending"), color: .secondaryLabelColor),newlines]]
        let form = NSGridView(views: lines)
        form.column(at: 0).xPlacement = .trailing
        form.column(at: 1).xPlacement = .fill
        form.column(at: 1).width = 260
        form.rowAlignment = .firstBaseline
        form.rowSpacing = 8
        let sub = stack([bom, trailing, filtered], spacing: 4, fill: false)
        let layout = stack([stack([label(tr("Export Copy…"), weight: .semibold),NSView(),excel], vertical: false),
                            form,sub], spacing: 12)

        let size = layout.fittingSize
        let container = NSView(frame: NSRect(x: 0, y: 0, width: size.width + 48, height: size.height + 24))
        container.addSubview(layout)
        layout.frame = NSRect(x: 24, y: 12, width: size.width, height: size.height)
        panel.title = tr("Export Converted Copy")
        panel.prompt = tr("Export")
        panel.canCreateDirectories = true
        panel.accessoryView = container
        if let directory = doc.fileURL?.deletingLastPathComponent() { panel.directoryURL = directory }
        changed(fields.separator)
        let stem = (tr("%@-converted.csv", doc.fileURL?.deletingPathExtension().lastPathComponent ?? tr("Untitled")) as NSString).deletingPathExtension
        panel.nameFieldStringValue = stem
    }
    @objc private func changed(_ sender: NSPopUpButton) {
        let cfg = fields.configuration(header: source.firstRowAsHeader)
        bom.isEnabled = cfg.encoding.supportsBOM
        if !bom.isEnabled { bom.state = .off }
        quoteStyle.isEnabled = cfg.quoting != .none
        if sender === fields.separator {
            let desired: UTType = cfg.delimiter == "\t" ? .tabSeparatedText : .commaSeparatedText
            if panel.allowedContentTypes != [desired] { panel.allowedContentTypes = [desired] }
            if #available(macOS 15, *) { panel.currentContentType = desired }
        }
    }
    @objc private func useExcel(_ sender: Any?) {
        fields.load(.init(encoding: .utf8, decimalMark: source.decimalMark, firstRowAsHeader: source.firstRowAsHeader))
        newlines.selectItem(at: 1)
        quoteStyle.selectItem(at: 1)
        bom.state = .on
        trailing.state = .on
        changed(fields.separator)
    }
    func present(for doc: CSVDocument, window: NSWindow) {
        panel.beginSheetModal(for: window) { [self, weak doc] result in
            guard result == .OK, let doc, let destination = panel.url else { return }
            do {
                // An edit can finish in the very event that requested this sheet.
                // Recheck the committed values instead of reusing a pending UI filter.
                let selection = filtered.state == .on ? doc.model.filteredRows(matching: filterText) : nil
                if selection?.isEmpty == true { throw CSVError.invalidConfiguration(tr("No Matching Rows")) }
                let configuration = fields.configuration(header: source.firstRowAsHeader)
                let output = CSVSerialization(lineEnding: delimiters[newlines.indexOfSelectedItem], hasFinalLineEnding: trailing.state == .on, hasByteOrderMark: bom.state == .on)
                try doc.exportConverted(to: destination, configuration: configuration, serialization: output,
                                        quoteStyle: styles[quoteStyle.indexOfSelectedItem],
                                        convertNumbers: configuration.decimalMark != source.decimalMark,
                                        filteredRows: selection)
            } catch { window.presentError(error) }
        }
    }
}

extension CSVDocument {
    @objc func convertFormat(_ sender: Any?) {
        guard commitPendingEditing(), let window = windowForSheet else { return }
        ExportPanel(self).present(for: self, window: window)
    }
}
