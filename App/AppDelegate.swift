import AppKit

let appName = "Table Tool Modern"

@MainActor
extension NSMenu {
    @discardableResult
    func action(_ key: String, _ action: Selector, _ shortcut: String = "",
                _ modifiers: NSEvent.ModifierFlags = [.command], symbol: String? = nil, target: AnyObject? = nil) -> NSMenuItem {
        let item = addItem(withTitle: tr(key), action: action, keyEquivalent: shortcut)
        item.target = target
        item.keyEquivalentModifierMask = modifiers
        if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return item
    }
    func child(_ key: String) -> NSMenu {
        let item = NSMenuItem()
        let submenu = NSMenu(title: tr(key))
        item.title = submenu.title
        item.submenu = submenu
        addItem(item)
        return submenu
    }
    func divider() { addItem(.separator()) }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var settings: SettingsController?
    private var help: HelpController?
    var grid: GridViewController? {
        (NSApp.mainWindow?.windowController?.document as? CSVDocument)?.gridController
    }
    func applicationWillFinishLaunching(_ notification: Notification) {
        Defaults.register()
        NSDocumentController.shared.autosavingDelay = 45
        NSWindow.allowsAutomaticWindowTabbing = true
        let bar = NSMenu()
        let app = bar.child(appName)
        app.action(tr("About %@", appName), #selector(about(_:)), target: self)
        app.divider()
        app.action("Settings…", #selector(showSettings(_:)), ",", symbol: "gearshape", target: self)
        app.divider()
        NSApp.servicesMenu = app.child("Services")
        app.divider()
        app.action(tr("Hide %@", appName), #selector(NSApplication.hide(_:)), "h")
        app.action("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
        app.action("Show All", #selector(NSApplication.unhideAllApplications(_:)))
        app.divider()
        app.action(tr("Quit %@", appName), #selector(NSApplication.terminate(_:)), "q")

        let file = bar.child("File")
        file.action("New", #selector(NSDocumentController.newDocument(_:)), "n")
        file.action("New Tab", #selector(NSResponder.newWindowForTab(_:)), "t", symbol: "plus.square.on.square")
        file.action("Open…", #selector(NSDocumentController.openDocument(_:)), "o")
        // AppKit inserts and maintains the sandbox-aware recent-document
        // menu following openDocument:. A second submenu would duplicate it.
        file.divider()
        file.action("Close", #selector(NSWindow.performClose(_:)), "w")
        file.action("Save", #selector(NSDocument.save(_:)), "s")
        file.action("Save As…", #selector(NSDocument.saveAs(_:)), "s", [.command, .shift])
        file.action("Revert to Saved…", #selector(NSDocument.revertToSaved(_:)))
        if CSVDocument.autosavesInPlace {
            file.action("Browse All Versions…", #selector(NSDocument.browseVersions(_:)))
        }
        file.divider()
        file.action("Convert Format and Export Copy…", #selector(CSVDocument.convertFormat(_:)), "e", [.command, .shift], symbol: "square.and.arrow.up")

        let edit = bar.child("Edit")
        edit.action("Undo", Selector(("undo:")), "z")
        edit.action("Redo", Selector(("redo:")), "z", [.command,.shift])
        edit.divider()
        edit.action("Cut", #selector(NSText.cut(_:)), "x")
        edit.action("Copy", #selector(NSText.copy(_:)), "c")
        edit.action("Paste", #selector(NSText.paste(_:)), "v")
        edit.action("Delete", #selector(NSText.delete(_:)))
        edit.action("Select All", #selector(NSText.selectAll(_:)), "a")
        edit.divider()
        func command(_ menu: NSMenu, _ key: String, _ method: Selector, _ shortcut: String = "",
                     _ modifiers: NSEvent.ModifierFlags = [.command], symbol: String? = nil) {
            let item = menu.action(key, #selector(route(_:)), shortcut, modifiers, symbol: symbol, target: self)
            item.representedObject = NSStringFromSelector(method)
        }
        command(edit, "Filter Rows…", #selector(GridViewController.find(_:)), "f", symbol: "magnifyingglass")
        command(edit, "Next Match", #selector(GridViewController.nextMatch(_:)), "g")
        command(edit, "Previous Match", #selector(GridViewController.previousMatch(_:)), "g", [.command,.shift])
        command(edit, "Clear Filter", #selector(GridViewController.clearSearch(_:)), "f", [.command,.option])

        let table = bar.child("Table")
        command(table, "Edit Cell…", #selector(GridViewController.editInSheet(_:)), "\r", [.command], symbol: "pencil")
        command(table, "Use First Row as Header", #selector(GridViewController.toggleHeader(_:)), "h", [.command,.shift])
        command(table, "Edit Selected Column Header…", #selector(GridViewController.editHeader(_:)))
        table.divider()
        command(table, "Add Row Above", #selector(GridViewController.rowAbove(_:)), "\r", [.control,.shift], symbol: "rectangle.stack.badge.plus")
        command(table, "Add Row Below", #selector(GridViewController.rowBelow(_:)), "\r", [.control])
        command(table, "Delete Selected Rows", #selector(GridViewController.deleteRows(_:)), symbol: "trash")
        table.divider()
        command(table, "Add Column Left", #selector(GridViewController.columnLeft(_:)), "k", [.command,.option,.shift], symbol: "rectangle.split.3x1")
        command(table, "Add Column Right", #selector(GridViewController.columnRight(_:)), "k", [.command,.option])
        command(table, "Delete Selected Columns", #selector(GridViewController.deleteColumns(_:)), symbol: "trash")
        table.divider()
        command(table, "Sort Ascending", #selector(GridViewController.sortAscending(_:)), symbol: "arrow.up")
        command(table, "Sort Descending", #selector(GridViewController.sortDescending(_:)), symbol: "arrow.down")

        let view = bar.child("View")
        command(view, "Toggle Inspector", #selector(GridViewController.toggleDetails(_:)), "i", [.command,.option], symbol: "sidebar.right")
        command(view, "Fit Columns to Contents", #selector(GridViewController.fitColumns(_:)), "0", [.command,.option], symbol: "arrow.left.and.right")
        command(view, "Alternating Row Colors", #selector(GridViewController.toggleStripes(_:)))
        view.divider()
        command(view, "Zoom In", #selector(GridViewController.zoomIn(_:)), "=")
        command(view, "Zoom Out", #selector(GridViewController.zoomOut(_:)), "-")
        command(view, "Actual Size", #selector(GridViewController.resetZoom(_:)), "0")
        view.divider()
        view.action("Show Toolbar", #selector(NSWindow.toggleToolbarShown(_:)), "t", [.command,.option])
        view.action("Customize Toolbar…", #selector(NSWindow.runToolbarCustomizationPalette(_:)))
        view.action("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command,.control])

        let window = bar.child("Window")
        window.action("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
        window.action("Zoom", #selector(NSWindow.performZoom(_:)))
        window.divider()
        window.action("Show Tab Bar", #selector(NSWindow.toggleTabBar(_:)), "t", [.command,.shift])
        window.action("Show All Tabs", #selector(NSWindow.toggleTabOverview(_:)))
        window.action("Move Tab to New Window", #selector(NSWindow.moveTabToNewWindow(_:)))
        window.action("Merge All Windows", #selector(NSWindow.mergeAllWindows(_:)))
        window.divider()
        window.action("Bring All to Front", #selector(NSApplication.arrangeInFront(_:)))
        NSApp.windowsMenu = window
        let guide = bar.child("Help")
        guide.action("Table Tool Help", #selector(showHelp(_:)), "?", symbol: "questionmark.circle", target: self)
        NSApp.helpMenu = guide
        NSApp.mainMenu = bar
        NotificationCenter.default.addObserver(self, selector: #selector(returnToDocument(_:)),
                                               name: NSWindow.willCloseNotification, object: nil)
    }
    /// Under some window-management configurations, closing a settings or
    /// document window leaves the app active with no key window. Let AppKit
    /// choose first. Only restore a visible document if it did not choose one.
    @objc private func returnToDocument(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, closing.isKeyWindow,
              closing.windowController is TableWindowController ||
              closing.windowController is SettingsController ||
              closing.windowController is HelpController else { return }
        DispatchQueue.main.async { [weak closing] in
            guard NSApp.isActive, NSApp.keyWindow == nil, NSApp.modalWindow == nil,
                  let next = NSApp.orderedWindows.first(where: {
                      $0 !== closing && $0.windowController is TableWindowController &&
                      $0.isVisible && !$0.isMiniaturized && $0.attachedSheet == nil
                  }) else { return }
            next.makeKeyAndOrderFront(nil)
        }
    }
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { true }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { NSDocumentController.shared.newDocument(self); return false }
        return true
    }
    @objc private func route(_ sender: NSMenuItem) {
        guard let grid, let method = sender.representedObject as? String else { return }
        NSApp.sendAction(NSSelectorFromString(method), to: grid, from: sender)
    }
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard menuItem.action == #selector(route(_:)) else { return true }
        guard let method = menuItem.representedObject as? String, let grid else { return false }
        return grid.allowed(NSSelectorFromString(method), item: menuItem)
    }
    @objc private func about(_ sender: Any?) {
        let details = tr("A native CSV and TSV editor for Apple silicon.\nBased on Table Tool 1.2.1 and Tabletool Swift.\nIndependent local build · MIT License")
        NSApp.orderFrontStandardAboutPanel(options: [.applicationName: appName,
            .credits: NSAttributedString(string: details, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor])])
    }
    @objc private func showSettings(_ sender: Any?) {
        if settings == nil { settings = SettingsController() }
        settings?.showWindow(self)
    }
    @objc private func showHelp(_ sender: Any?) {
        if help == nil { help = HelpController() }
        help?.showWindow(self)
    }
}
