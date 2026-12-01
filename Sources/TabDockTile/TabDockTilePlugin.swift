import AppKit

// The Dock hosts this object even while Tab is closed. A running app's
// applicationIconImage alone cannot replace the Dock's cached, inactive icon.
@MainActor
@objc(TabDockTilePlugin)
final class TabDockTilePlugin: NSObject, @preconcurrency NSDockTilePlugIn {
    private var tile: NSDockTile?
    private let defaults = UserDefaults(suiteName: "com.kioskbrowser.mac")!
    private let iconChanged = Notification.Name("com.kioskbrowser.mac.iconChanged")

    func setDockTile(_ dockTile: NSDockTile?) {
        DistributedNotificationCenter.default().removeObserver(self)
        tile?.contentView = nil
        tile = dockTile
        guard dockTile != nil else { return }
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(iconDidChange), name: iconChanged,
            object: "com.kioskbrowser.mac", suspensionBehavior: .deliverImmediately)
        updateIcon(isPink: defaults.bool(forKey: "tab.theme.pink.v1"))
    }

    @objc private func iconDidChange(_ notification: Notification) {
        updateIcon(isPink: notification.userInfo?["isPink"] as? Bool
                   ?? defaults.bool(forKey: "tab.theme.pink.v1"))
    }

    private func updateIcon(isPink: Bool) {
        guard let tile,
              let url = Bundle(for: Self.self).url(forResource: isPink ? "AppIconPink" : "AppIcon", withExtension: "icns"),
              let image = NSImage(contentsOf: url) else { return }
        // Always draw an explicit image, including the normal variant. Clearing
        // the view would expose the icon the Dock cached before the last switch.
        let view = NSImageView(frame: NSRect(origin: .zero, size: tile.size))
        view.image = image
        view.imageScaling = .scaleProportionallyUpOrDown
        view.autoresizingMask = [.width, .height]
        tile.contentView = view
        tile.display()
    }
}
