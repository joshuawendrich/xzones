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
        menu.addItem(ActionItem("Quit XZones", key: "q") { NSApp.terminate(nil) })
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
            for count in 1...LayoutSettings.maxZoneCount {
                let item = ActionItem("\(count)") { [weak self] in
                    self?.update(workArea) { $0.zoneCount = count }
                }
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
