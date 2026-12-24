import AppKit
import os
import XZonesCore

/// Turns raw mouse events into "Shift-drag a window into a zone". This plays the role of
/// FancyZones' WindowMouseSnap together with the MoveSizeStart/Update/End handling in FancyZones.cpp.
///
/// Windows tells FancyZones when a window drag starts. macOS doesn't, so XZones infers it:
///
///     idle ──mouse down──▶ pressed ──first drag──▶ tracking ──window moved──▶ moving
///                                         │                 │
///                                         ▼                 ▼  resized, or cursor far away
///                                      ignored ◀────────────┘  while the window stays put
///
/// Accessibility calls are IPC to other apps, so none happen on a plain click. The first one
/// happens on the first drag event, and they stop once the drag is known to move a window.
@MainActor
final class DragSnapController {
    private struct Session {
        let window: AXWindow
        let startCursor: CGPoint
        let startOrigin: CGPoint
        let startSize: CGSize
        var isMoving = false
        var workArea: WorkArea?
        var zones: [Zone] = []
        var selected: [Int] = []
    }

    private enum State {
        case idle
        case pressed(CGPoint)
        case tracking(Session)
        case ignored
    }

    /// If the cursor moves this far but the window stays put, the drag is something else, such
    /// as a text selection or a drag inside the window's content.
    private static let notAWindowDragDistance: CGFloat = 40

    private var state = State.idle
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
            state = .pressed(point)
        case .dragged(let point, let shift):
            dragged(to: point, shift: shift)
        case .up:
            finish()
        }
    }

    private func dragged(to point: CGPoint, shift: Bool) {
        switch state {
        case .idle, .ignored:
            return
        case .pressed(let start):
            state = beginSession(at: start)
            if case .tracking = state { dragged(to: point, shift: shift) }
        case .tracking(var session):
            if !session.isMoving {
                guard let next = detectMove(session, cursor: point) else {
                    state = .ignored
                    return
                }
                session = next
                guard session.isMoving else {
                    state = .tracking(session)
                    return
                }
                log.debug("Window drag detected (pid \(session.window.pid))")
            }
            updateZones(&session, cursor: point, shift: shift)
            state = .tracking(session)
        }
    }

    private func beginSession(at start: CGPoint) -> State {
        guard let window = AXWindow.at(start),
              window.pid != ProcessInfo.processInfo.processIdentifier,
              window.canBeSnapped,
              let origin = window.position,
              let size = window.size else { return .ignored }
        return .tracking(Session(window: window, startCursor: start, startOrigin: origin, startSize: size))
    }

    /// Returns the session with `isMoving` set once the window follows the cursor, or nil if this
    /// drag isn't moving the window.
    private func detectMove(_ session: Session, cursor: CGPoint) -> Session? {
        guard let origin = session.window.position, let size = session.window.size else { return nil }
        if size != session.startSize {
            return nil // The user is resizing, which FancyZones doesn't snap either.
        }
        if origin != session.startOrigin {
            var moving = session
            moving.isMoving = true
            return moving
        }
        let distance = hypot(cursor.x - session.startCursor.x, cursor.y - session.startCursor.y)
        return distance > Self.notAWindowDragDistance ? nil : session
    }

    private func updateZones(_ session: inout Session, cursor: CGPoint, shift: Bool) {
        guard shift, let screen = ScreenGeometry.screen(containingQuartzPoint: cursor) else {
            session.selected = []
            overlay.hide()
            return
        }

        let workArea = screen.workArea
        if workArea != session.workArea {
            // The cursor moved to another screen (or this is the first update): load its layout.
            session.workArea = workArea
            session.zones = LayoutConfigurator.zones(
                for: layouts.layout(forScreen: workArea.screenID),
                workAreaWidth: workArea.width,
                workAreaHeight: workArea.height
            )
        }

        let relative = (
            x: Int((cursor.x - workArea.quartzFrame.minX).rounded(.down)),
            y: Int((cursor.y - workArea.quartzFrame.minY).rounded(.down))
        )
        let radius = layouts.layout(forScreen: workArea.screenID).sensitivityRadius
        session.selected = ZoneSelector.zoneIndices(at: relative, zones: session.zones, sensitivityRadius: radius)

        if session.zones.isEmpty {
            overlay.hide()
        } else {
            overlay.show(zones: session.zones, highlighted: session.selected, on: workArea)
        }
    }

    private func finish() {
        defer {
            state = .idle
            overlay.hide()
        }
        // `selected` is cleared as soon as Shift is released during the drag, so a non-empty
        // selection means Shift was held on the last drag event.
        guard case .tracking(let session) = state,
              session.isMoving,
              let workArea = session.workArea,
              let zoneRect = ZoneSelector.boundingRect(of: session.selected, in: session.zones) else { return }

        let target = CGRect(
            x: workArea.quartzFrame.minX + CGFloat(zoneRect.left),
            y: workArea.quartzFrame.minY + CGFloat(zoneRect.top),
            width: CGFloat(zoneRect.width),
            height: CGFloat(zoneRect.height)
        )
        let window = session.window
        log.debug("Snapping to zones \(session.selected) at \(target.debugDescription, privacy: .public)")

        // Let the window server finish its own drag handling first. Otherwise the final drag
        // position can land after our move and win.
        DispatchQueue.main.async {
            window.setFrame(target)
        }
    }
}
