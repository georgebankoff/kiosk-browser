import AppKit

private final class SitePickerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class SitePickerScrollView: NSScrollView {
    var allowsScrolling = false

    override func scrollWheel(with event: NSEvent) {
        guard allowsScrolling else { return }
        super.scrollWheel(with: event)
    }
}

private final class SitePickerTable: NSTableView {
    var choose: (() -> Void)?
    var cancel: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: choose?()
        case 53: cancel?()
        default: super.keyDown(with: event)
        }
    }
}

private final class SitePickerRow: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        AppTheme.shared.accentNSColor.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 4), xRadius: 10, yRadius: 10).fill()
    }
}

@MainActor
final class SitePickerController: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private let visibleSiteLimit = 5
    private let rowHeight: CGFloat = 40
    private var panel: SitePickerPanel?
    private var table: SitePickerTable?
    private var sites: [URL] = []
    private var select: ((URL) -> Void)?
    private var mouseMonitor: Any?
    var isVisible: Bool { panel != nil }

    func show(in parent: NSWindow, sites: [URL], currentURL: URL?, select: @escaping (URL) -> Void) {
        if let panel, let table {
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(table)
            return
        }
        guard !sites.isEmpty else { return }
        self.sites = sites
        self.select = select
        let panel = SitePickerPanel(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isFloatingPanel = false
        panel.hidesOnDeactivate = false
        panel.level = parent.level
        panel.setAccessibilityLabel("Choose Website")
        let content = NSView()
        content.wantsLayer = true
        content.layer?.cornerRadius = 22
        content.layer?.masksToBounds = true
        content.layer?.borderWidth = 1
        content.layer?.backgroundColor = AppTheme.windowBackground.cgColor
        content.layer?.borderColor = AppTheme.borderColor.cgColor
        panel.contentView = content

        let title = NSTextField(labelWithString: "Choose Website")
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.textColor = .secondaryLabelColor
        let table = SitePickerTable()
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("website"))
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .plain
        table.rowHeight = rowHeight
        table.intercellSpacing = .zero
        table.autoresizingMask = [.width]
        table.backgroundColor = AppTheme.windowBackground
        table.allowsEmptySelection = false
        table.allowsMultipleSelection = false
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.focusRingType = .none
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(chooseWebsite)
        table.choose = { [weak self] in self?.chooseWebsite() }
        table.cancel = { [weak self] in self?.dismiss() }
        table.setAccessibilityLabel("Permitted websites")
        let scroll = SitePickerScrollView()
        scroll.allowsScrolling = sites.count > visibleSiteLimit
        scroll.documentView = table
        scroll.hasVerticalScroller = scroll.allowsScrolling
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScrollElasticity = scroll.allowsScrolling ? .automatic : .none
        scroll.horizontalScrollElasticity = .none
        scroll.automaticallyAdjustsContentInsets = false
        scroll.drawsBackground = false
        for view in [title, scroll] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
            title.heightAnchor.constraint(equalToConstant: 20),
            title.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            title.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            scroll.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12)
        ])
        self.panel = panel
        self.table = table
        reposition(in: parent)
        table.reloadData()
        let host = currentURL?.host?.lowercased() ?? ""
        let selected = sites.firstIndex { site in
            guard let domain = site.host else { return false }
            return host == domain || host.hasSuffix("." + domain)
        } ?? 0
        table.selectRowIndexes(IndexSet(integer: selected), byExtendingSelection: false)
        table.scrollRowToVisible(selected)
        parent.addChildWindow(panel, ordered: .above)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(table)
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                if let self, event.window !== self.panel { self.dismiss() }
            }
            return event
        }
    }

    func reposition(in parent: NSWindow) {
        let width = max(240, min(440, parent.frame.width - 48))
        let height = CGFloat(min(visibleSiteLimit, sites.count)) * rowHeight + 60
        panel?.setFrame(NSRect(x: parent.frame.midX - width / 2, y: parent.frame.midY - height / 2,
                              width: width, height: height), display: true)
        if let table {
            table.setFrameSize(NSSize(width: width - 24, height: table.frame.height))
            table.tableColumns.first?.width = width - 24
        }
    }

    func dismiss() {
        guard let panel else { return }
        let parent = panel.parent
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        mouseMonitor = nil
        parent?.removeChildWindow(panel)
        table?.dataSource = nil
        table?.delegate = nil
        panel.orderOut(nil)
        panel.close()
        self.panel = nil
        table = nil
        sites = []
        select = nil
        parent?.makeKeyAndOrderFront(nil)
    }

    @objc private func chooseWebsite() {
        guard let table, sites.indices.contains(table.selectedRow) else { return }
        let url = sites[table.selectedRow]
        let action = select
        dismiss()
        action?(url)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { sites.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard sites.indices.contains(row) else { return nil }
        let cell = NSTableCellView()
        let label = NSTextField(labelWithString: sites[row].host ?? sites[row].absoluteString)
        label.font = .systemFont(ofSize: 14)
        label.textColor = row == tableView.selectedRow ? .white : .labelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(label)
        cell.textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -12),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { SitePickerRow() }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard let table else { return }
        for row in 0..<table.numberOfRows {
            let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? NSTableCellView
            cell?.textField?.textColor = row == table.selectedRow ? .white : .labelColor
        }
    }
}
