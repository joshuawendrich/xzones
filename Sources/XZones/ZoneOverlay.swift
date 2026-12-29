// Portions of this file are derived from Microsoft PowerToys (FancyZones),
// Copyright (c) Microsoft Corporation, licensed under the MIT License.
// See THIRD_PARTY_NOTICES.md for the full license text.

import AppKit
import XZonesCore

/// The translucent zone preview shown while dragging. FancyZones draws this in
/// ZonesOverlay.cpp. Here it is a borderless panel that floats above all windows and lets
/// every click pass through.
@MainActor
final class ZoneOverlay {
    private let panel: NSPanel
    private let zonesView = ZonesView()
    private var shownWorkArea: WorkArea?

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.isReleasedWhenClosed = false
        // Above normal and floating windows, so the zones are visible over the dragged window.
        panel.level = .statusBar
        // Show on whichever Space is active, including next to full-screen apps.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.contentView = zonesView
    }

    /// `zones` are relative to `workArea`. Redraws only when something changed, because this is
    /// called for every mouse-drag event.
    func show(zones: [Zone], highlighted: [Int], on workArea: WorkArea) {
        flashGeneration += 1 // A drag takes over from a running preview.
        present(zones: zones, highlighted: highlighted, on: workArea)
    }

    /// Briefly shows a layout after the user picks it, like FancyZones' FlashZones.
    func flash(zones: [Zone], on workArea: WorkArea) {
        flashGeneration += 1
        let generation = flashGeneration
        present(zones: zones, highlighted: [], on: workArea)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            MainActor.assumeIsolated {
                // Skip the hide if a drag or a newer preview has taken over the overlay since.
                guard let self, self.flashGeneration == generation else { return }
                self.hide()
            }
        }
    }

    private var flashGeneration = 0

    private func present(zones: [Zone], highlighted: [Int], on workArea: WorkArea) {
        if shownWorkArea != workArea {
            panel.setFrame(workArea.cocoaFrame, display: false)
            shownWorkArea = workArea
        }
        zonesView.update(zones: zones, highlighted: Set(highlighted))
        if !panel.isVisible {
            // orderFrontRegardless works even though XZones is never the active app.
            panel.orderFrontRegardless()
        }
    }

    func hide() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        zonesView.update(zones: [], highlighted: [])
    }

    var isVisible: Bool { panel.isVisible }
}

private final class ZonesView: NSView {
    private var zones: [Zone] = []
    private var highlighted: Set<Int> = []

    // FancyZones defaults from Settings.h: zoneColor, zoneBorderColor, zoneHighlightColor,
    // zoneNumberColor, with zoneHighlightOpacity 50 %.
    private let opacity = 0.5
    private let fill = NSColor(srgbRed: 0xAA / 255, green: 0xCD / 255, blue: 0xFF / 255, alpha: 1)
    private let highlight = NSColor(srgbRed: 0x00 / 255, green: 0x8C / 255, blue: 0xFF / 255, alpha: 1)

    /// A flipped view has its origin at the top-left, so zone rectangles can be drawn as-is.
    override var isFlipped: Bool { true }

    func update(zones: [Zone], highlighted: Set<Int>) {
        guard zones != self.zones || highlighted != self.highlighted else { return }
        self.zones = zones
        self.highlighted = highlighted
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        for zone in zones {
            let r = zone.rect
            let rect = CGRect(x: r.left, y: r.top, width: r.width, height: r.height).insetBy(dx: 1, dy: 1)
            let path = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
            let isHighlighted = highlighted.contains(zone.index)

            (isHighlighted ? highlight : fill).withAlphaComponent(opacity).setFill()
            path.fill()
            NSColor.white.withAlphaComponent(isHighlighted ? 0.9 : 0.6).setStroke()
            path.lineWidth = 2
            path.stroke()

            drawNumber(zone.index + 1, in: rect, highlighted: isHighlighted)
        }
    }

    private func drawNumber(_ number: Int, in rect: CGRect, highlighted: Bool) {
        let string = "\(number)"
        // Fit the number into the zone: at most a third of its height and 70 % of its width.
        // Digits are about 0.6 em wide in the system font.
        let widthLimit = rect.width * 0.7 / (0.6 * CGFloat(string.count))
        let fontSize = min(48, rect.height / 3, widthLimit)
        guard fontSize >= 9 else { return } // Too small to read, e.g. 64 thin columns.

        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .semibold),
            .foregroundColor: highlighted ? NSColor.white : NSColor.black.withAlphaComponent(0.7),
        ]
        let text = NSAttributedString(string: string, attributes: attributes)
        let size = text.size()
        text.draw(at: CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
    }
}
