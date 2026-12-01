// Run with: xcrun swift scripts/verify-dock-plugin.swift dist/Tab.app [pink|normal]
// Loads the shipped plug-in in a separate process, without launching Tab.
import AppKit

@MainActor
final class RecordingDockTile: NSDockTile {
    private var view: NSView?
    var redraws = 0
    override var size: NSSize { NSSize(width: 128, height: 128) }
    override var contentView: NSView? {
        get { view }
        set { view = newValue }
    }
    override func display() { redraws += 1 }
}

@MainActor
func verify() throws {
    let appURL = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
    let app = Bundle(url: appURL)!
    let pluginName = app.object(forInfoDictionaryKey: "NSDockTilePlugIn") as! String
    let bundle = Bundle(url: appURL.appendingPathComponent("Contents/PlugIns/\(pluginName)"))!
    try bundle.loadAndReturnError()
    guard let type = bundle.principalClass as? NSObject.Type else { fatalError("Missing plug-in principal class") }
    let object = type.init()
    guard let plugin = object as? NSDockTilePlugIn else { fatalError("Principal class does not implement NSDockTilePlugIn") }
    let tile = RecordingDockTile()
    func check(_ pink: Bool) {
        let name = pink ? "AppIconPink" : "AppIcon"
        let expected = NSImage(contentsOf: app.url(forResource: name, withExtension: "icns")!)!
        guard let view = tile.contentView as? NSImageView,
              view.image?.tiffRepresentation == expected.tiffRepresentation else {
            fatalError("Dock plug-in rendered the wrong icon (expected \(name))")
        }
        precondition(view.autoresizingMask.contains([.width, .height]))
    }
    let saved = UserDefaults(suiteName: "com.kioskbrowser.mac")!.bool(forKey: "tab.theme.pink.v1")
    if CommandLine.arguments.count > 2 {
        precondition(saved == (CommandLine.arguments[2] == "pink"), "Persisted theme differs from expected theme")
    }
    plugin.setDockTile(tile)
    check(saved)
    for pink in [!saved, saved] {
        // Invoke the update receiver on this test instance only. Never change
        // the user's preferences or send a notification to their actual Dock.
        let notification = Notification(name: .init("com.kioskbrowser.mac.iconChanged"),
                                        object: "com.kioskbrowser.mac", userInfo: ["isPink": pink])
        object.perform(NSSelectorFromString("iconDidChange:"), with: notification)
        check(pink)
    }
    precondition(tile.redraws == 3)
    plugin.setDockTile(nil)
    precondition(tile.contentView == nil, "Detached tiles must release their content")
    plugin.setDockTile(tile)
    check(saved)
    plugin.setDockTile(nil)
    print("Dock plug-in passed: independent host, saved icon, both switches, detach and reload.")
}
try MainActor.assumeIsolated { try verify() }
