import AppKit

@main
struct XZonesApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        // Menu-bar only: no Dock icon, no main menu. Info.plist sets LSUIElement for the bundled
        // app; this line covers running the bare binary during development.
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
