import AppKit
import os
import XZonesCore

/// Turns mouse events into "Shift-drag a window into a zone". This plays the role of FancyZones'
/// WindowMouseSnap together with the MoveSizeStart/Update/End handling in FancyZones.cpp.
///
/// The rule is simple: **the overlay is visible while a window is being moved and Shift is down.**
///
/// - "A window is being moved" comes from `WindowDragDetector`, fed with window-server frames.
/// - Shift and Ctrl are read from the live key state.
/// - Everything is re-evaluated in one place, `refresh()`, on every drag event and on a 60 Hz
///   tick. The tick covers key changes while the mouse is still and recovers a lost mouse-up.
///
/// Accessibility (IPC to the dragged app) is used only once, after the drop, to move the window.
@MainActor
final class DragSnapController {
    private static let pollInterval: TimeInterval = 1.0 / 60

    private var detector = WindowDragDetector()
    private var cursor = CGPoint.zero
    private var modifiers = DragModifiers(CGEventFlags())
    private var workArea: WorkArea?
    private var zones: [Zone] = []
    private var highlighted = HighlightedZones()
    private var pollTimer: Timer?

    private let overlay: ZoneOverlay
    private let layouts: LayoutStore
    private let log = Logger(subsystem: "com.joshuawendrich.xzones", category: "DragSnap")

    init(overlay: ZoneOverlay, layouts: LayoutStore) {
        self.overlay = overlay
        self.layouts = layouts
    }

    func handle(_ event: MouseEventTap.Event) {
        switch event {
        case .down(let point):
            endDrag()
            cursor = point
            // Capture the window right at mouse down, before it can move away from the cursor.
            detector.mouseDown(on: WindowServer.window(at: point))
        case .dragged(let point):
            cursor = point
            startPolling()
            refresh()
        case .up(let point):
            cursor = point
            drop()
        }
    }

    // MARK: - The single update path

    private func refresh() {
        let wasMoving = detector.movingWindow != nil
        detector.update(cursor: cursor, windowAt: WindowServer.window(at:), frameOf: WindowServer.frame(of:))
        if !wasMoving, let window = detector.movingWindow {
            log.debug("Window drag detected (window \(window.id), pid \(window.pid))")
        }
        modifiers = .current
        updateOverlay()
    }

    /// Mirrors WindowMouseSnap::MoveSizeUpdate.
    private func updateOverlay() {
        guard detector.movingWindow != nil,
              modifiers.shift,
              let screen = ScreenGeometry.screen(containingQuartzPoint: cursor) else {
            // Leaving snapping mode clears the selection and the Ctrl anchor (SwitchSnappingMode).
            highlighted.reset()
            overlay.hide()
            return
        }

        let current = screen.workArea
        if current != workArea {
            // First update, or the cursor moved to another screen: load that screen's layout.
            // FancyZones resets the highlighted zones here too, so a Ctrl anchor never spans screens.
            workArea = current
            highlighted.reset()
            zones = LayoutConfigurator.zones(
                for: layouts.layout(forScreen: current.screenID),
                workAreaWidth: current.width,
                workAreaHeight: current.height
            )
        }

        highlighted.update(
            point: (
                x: Int((cursor.x - current.quartzFrame.minX).rounded(.down)),
                y: Int((cursor.y - current.quartzFrame.minY).rounded(.down))
            ),
            layoutZones: zones,
            sensitivityRadius: layouts.layout(forScreen: current.screenID).sensitivityRadius,
            selectManyZones: modifiers.control
        )

        if zones.isEmpty {
            overlay.hide()
        } else {
            overlay.show(zones: zones, highlighted: highlighted.zones, on: current)
        }
    }

    // MARK: - Polling

    private func startPolling() {
        guard pollTimer == nil else { return }
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // Common modes keep the timer firing while one of XZones' menus is open.
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private func tick() {
        // If the button is already up, the mouse-up event was lost (e.g. the tap was briefly
        // disabled). Treat it as the drop instead of leaving the overlay on screen.
        guard NSEvent.pressedMouseButtons & 1 != 0 else {
            log.notice("Mouse-up event was missed, finishing the drag from the poll")
            drop()
            return
        }
        if let location = CGEvent(source: nil)?.location {
            cursor = location
        }
        refresh()
    }

    // MARK: - Drop

    private func drop() {
        defer { endDrag() }

        // Decide from the state at release. This covers pressing Shift or Ctrl just before
        // letting go without moving the mouse.
        refresh()

        guard let window = detector.movingWindow,
              let workArea,
              let zoneRect = ZoneSelector.boundingRect(of: highlighted.zones, in: zones) else { return }

        let target = CGRect(
            x: workArea.quartzFrame.minX + CGFloat(zoneRect.left),
            y: workArea.quartzFrame.minY + CGFloat(zoneRect.top),
            width: CGFloat(zoneRect.width),
            height: CGFloat(zoneRect.height)
        )
        let currentFrame = WindowServer.frame(of: window.id) ?? window.frame
        let zoneIndices = highlighted.zones
        let log = self.log

        // Run the Accessibility calls after the event-tap callback has returned: they are IPC to
        // the dragged app and can take a moment. This also lets the window server finish its own
        // drag handling first, so the final drag position can't land after our move.
        DispatchQueue.main.async {
            guard let axWindow = AXWindow.matching(pid: window.pid, frame: currentFrame) else {
                log.error("No Accessibility window found for pid \(window.pid)")
                return
            }
            guard axWindow.canBeSnapped else { return }
            log.debug("Snapping to zones \(zoneIndices) at \(target.debugDescription, privacy: .public)")
            axWindow.setFrame(target)
        }
    }

    private func endDrag() {
        pollTimer?.invalidate()
        pollTimer = nil
        detector.reset()
        highlighted.reset()
        workArea = nil
        zones = []
        overlay.hide()
    }
}
