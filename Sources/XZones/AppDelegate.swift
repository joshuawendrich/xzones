import AppKit
import XZonesCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let layouts = LayoutStore()
    private let overlay = ZoneOverlay()
    private let eventTap = MouseEventTap()
    private lazy var dragSnap = DragSnapController(overlay: overlay, layouts: layouts)

    private var statusItem: NSStatusItem?
    private var permissionTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.split.3x1", accessibilityDescription: "XZones")
        let menu = NSMenu()
        menu.delegate = self // Rebuilt in menuNeedsUpdate, so it always lists the current screens.
        item.menu = menu
        statusItem = item

        eventTap.handler = { [weak self] event in self?.dragSnap.handle(event) }

        if AccessibilityPermission.isGranted {
            eventTap.start()
        } else {
            AccessibilityPermission.requestWithPrompt()
            waitForPermission()
        }
    }

    /// There is no notification for "permission granted", so poll until the user flips the switch.
    private func waitForPermission() {
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, AccessibilityPermission.isGranted else { return }
                self.permissionTimer?.invalidate()
                self.permissionTimer = nil
                self.eventTap.start()
            }
        }
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if !eventTap.isRunning {
            menu.addItem(.disabled("Accessibility permission needed"))
            menu.addItem(ActionItem("Open Accessibility Settings…") { AccessibilityPermission.openSystemSettings() })
        } else {
            menu.addItem(.disabled("Hold ⇧ while dragging a window"))
        }

        for screen in NSScreen.screens {
            menu.addItem(.separator())
            addLayoutItems(for: screen.workArea, to: menu)
        }

        menu.addItem(.separator())
        menu.addItem(ActionItem("About XZones") { Self.showAboutPanel() })
        menu.addItem(ActionItem("Quit XZones", key: "q") { NSApp.terminate(nil) })
    }

    /// The standard About panel, with the third-party notices as credits. Shipping the notices in
    /// the app is what the MIT license of the FancyZones-derived code requires.
    private static func showAboutPanel() {
        var options: [NSApplication.AboutPanelOptionKey: Any] = [:]
        if let url = Bundle.main.url(forResource: "THIRD_PARTY_NOTICES", withExtension: "md"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            options[.credits] = NSAttributedString(
                string: text,
                attributes: [
                    .font: NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular),
                    .foregroundColor: NSColor.labelColor,
                ]
            )
        }
        // A menu-bar app is never active on its own, so bring it forward or the panel opens behind other windows.
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: options)
    }

    private func addLayoutItems(for workArea: WorkArea, to menu: NSMenu) {
        let current = layouts.layout(forScreen: workArea.screenID)
        menu.addItem(.disabled(workArea.screenName))

        let layoutMenu = NSMenu()
        for type in LayoutType.allCases {
            let item = ActionItem(type.displayName) { [weak self] in
                self?.update(workArea) { $0.type = type }
            }
            item.state = current.type == type ? .on : .off
            layoutMenu.addItem(item)
        }
        menu.addItem(.submenu("Layout: \(current.type.displayName)", layoutMenu))

        if current.type.usesZoneCount {
            let countMenu = NSMenu()
            // Enable/disable items explicitly instead of letting AppKit decide from target/action.
            countMenu.autoenablesItems = false
            for count in LayoutSettings.zoneCountOptions {
                if count > 16, countMenu.items.last?.isSeparatorItem == false {
                    countMenu.addItem(.separator())
                }
                var candidate = current
                candidate.zoneCount = count
                // FancyZones silently drops a layout whose zones don't fit (e.g. 64 rows with
                // spacing). Say so in the menu instead of showing an empty overlay.
                let fits = !LayoutConfigurator.zones(for: candidate, workAreaWidth: workArea.width, workAreaHeight: workArea.height).isEmpty
                let item = ActionItem(fits ? "\(count)" : "\(count) – doesn't fit this screen") { [weak self] in
                    self?.update(workArea) { $0.zoneCount = count }
                }
                item.isEnabled = fits
                item.state = current.zoneCount == count ? .on : .off
                countMenu.addItem(item)
            }
            menu.addItem(.submenu("Zones: \(current.zoneCount)", countMenu))

            let spacing = ActionItem("Space Around Zones") { [weak self] in
                self?.update(workArea) { $0.showSpacing.toggle() }
            }
            spacing.state = current.showSpacing ? .on : .off
            menu.addItem(spacing)
        }
    }

    private func update(_ workArea: WorkArea, _ change: (inout LayoutSettings) -> Void) {
        var layout = layouts.layout(forScreen: workArea.screenID)
        change(&layout)
        layouts.setLayout(layout, forScreen: workArea.screenID)

        let zones = LayoutConfigurator.zones(for: layout, workAreaWidth: workArea.width, workAreaHeight: workArea.height)
        if zones.isEmpty {
            overlay.hide()
        } else {
            overlay.flash(zones: zones, on: workArea)
        }
    }
}

/// NSMenuItem with a closure instead of the target/selector pair.
private final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, key: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func run() { handler() }
}

private extension NSMenuItem {
    static func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    static func submenu(_ title: String, _ submenu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }
}
