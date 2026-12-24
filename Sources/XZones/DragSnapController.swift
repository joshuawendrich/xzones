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
///                                         ▼                 ▼  resized, or the window stays put
///                                      ignored ◀────────────┘  although the cursor moved away
///
/// Accessibility calls are IPC to other apps, so none happen on a plain click. The first one
/// happens on the first drag event, and they stop once the drag is known to move a window.
///
/// While moving: Shift shows the zones ("snapping mode"), and Ctrl additionally selects every zone
/// between the zone where Ctrl was pressed and the zone under the cursor.
@MainActor
final class DragSnapController {
    private struct Session {
        let window: AXWindow
        let startCursor: CGPoint
        let startTime: TimeInterval
        let startOrigin: CGPoint
        let startSize: CGSize
        var isMoving = false
        var cursor: CGPoint
        var modifiers = DragModifiers(CGEventFlags())
        var workArea: WorkArea?
        var zones: [Zone] = []
        var highlighted = HighlightedZones()
    }

    private enum State {
        case idle
        case pressed(CGPoint, TimeInterval)
        case tracking(Session)
        case ignored
    }

    /// A drag counts as "not a window drag" (text selection, drawing, dragging inside the content)
    /// only if the window stays put although the cursor moved this far *and* this much time
    /// passed. The time part matters because an app can report its new window position a few
    /// events late, and a fast drag covers the distance before that.
    private static let notAWindowDragDistance: CGFloat = 40
    private static let notAWindowDragDelay: TimeInterval = 0.3

    /// Shift and Ctrl can change while the mouse is still, which produces no mouse events.
    /// FancyZones handles this with a separate keyboard hook. Here the modifier state is polled,
    /// only while a window is being dragged.
    private static let modifierPollInterval: TimeInterval = 1.0 / 60

    private var state = State.idle
    private var modifierPollTimer: Timer?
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
            stopModifierPolling()
            state = .pressed(point, ProcessInfo.processInfo.systemUptime)
        case .dragged(let point, let modifiers):
            dragged(to: point, modifiers: modifiers)
        case .up(let point):
            finish(at: point)
        }
    }

    private func dragged(to point: CGPoint, modifiers: DragModifiers) {
        switch state {
        case .idle, .ignored:
            return
        case .pressed(let start, let time):
            state = beginSession(at: start, time: time, cursor: point)
            if case .tracking = state { dragged(to: point, modifiers: modifiers) }
        case .tracking(var session):
            session.cursor = point
            if !session.isMoving {
                guard let next = detectMove(session) else {
                    state = .ignored
                    return
                }
                session = next
                guard session.isMoving else {
                    state = .tracking(session)
                    return
                }
                log.debug("Window drag detected (pid \(session.window.pid))")
                startModifierPolling()
            }
            session.modifiers = modifiers
            updateZones(&session)
            state = .tracking(session)
        }
    }

    private func beginSession(at start: CGPoint, time: TimeInterval, cursor: CGPoint) -> State {
        guard let window = AXWindow.at(start),
              window.pid != ProcessInfo.processInfo.processIdentifier,
              window.canBeSnapped,
              let origin = window.position,
              let size = window.size else { return .ignored }
        return .tracking(Session(window: window, startCursor: start, startTime: time, startOrigin: origin, startSize: size, cursor: cursor))
    }

    /// Returns the session with `isMoving` set once the window follows the cursor, or nil if this
    /// drag isn't moving the window.
    private func detectMove(_ session: Session) -> Session? {
        guard let origin = session.window.position, let size = session.window.size else { return nil }
        if size != session.startSize {
            return nil // The user is resizing, which FancyZones doesn't snap either.
        }
        if origin != session.startOrigin {
            var moving = session
            moving.isMoving = true
            return moving
        }
        let distance = hypot(session.cursor.x - session.startCursor.x, session.cursor.y - session.startCursor.y)
        let elapsed = ProcessInfo.processInfo.systemUptime - session.startTime
        let isSomethingElse = distance > Self.notAWindowDragDistance && elapsed > Self.notAWindowDragDelay
        return isSomethingElse ? nil : session
    }

    /// Shows, updates or hides the overlay for the session's cursor and modifier state.
    /// Mirrors WindowMouseSnap::MoveSizeUpdate.
    private func updateZones(_ session: inout Session) {
        guard session.modifiers.shift, let screen = ScreenGeometry.screen(containingQuartzPoint: session.cursor) else {
            // Leaving snapping mode clears the selection and the Ctrl anchor (SwitchSnappingMode).
            session.highlighted.reset()
            overlay.hide()
            return
        }

        let workArea = screen.workArea
        if workArea != session.workArea {
            // The cursor moved to another screen (or this is the first update): load its layout.
            // FancyZones also resets the highlighted zones here, so a Ctrl anchor never spans screens.
            session.workArea = workArea
            session.highlighted.reset()
            session.zones = LayoutConfigurator.zones(
                for: layouts.layout(forScreen: workArea.screenID),
                workAreaWidth: workArea.width,
                workAreaHeight: workArea.height
            )
        }

        let relative = (
            x: Int((session.cursor.x - workArea.quartzFrame.minX).rounded(.down)),
            y: Int((session.cursor.y - workArea.quartzFrame.minY).rounded(.down))
        )
        session.highlighted.update(
            point: relative,
            layoutZones: session.zones,
            sensitivityRadius: layouts.layout(forScreen: workArea.screenID).sensitivityRadius,
            selectManyZones: session.modifiers.control
        )

        if session.zones.isEmpty {
            overlay.hide()
        } else {
            overlay.show(zones: session.zones, highlighted: session.highlighted.zones, on: workArea)
        }
    }

    // MARK: - Modifier polling

    private func startModifierPolling() {
        stopModifierPolling()
        let timer = Timer(timeInterval: Self.modifierPollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollModifiers() }
        }
        // Common modes keep the timer firing while one of XZones' menus is open.
        RunLoop.main.add(timer, forMode: .common)
        modifierPollTimer = timer
    }

    private func stopModifierPolling() {
        modifierPollTimer?.invalidate()
        modifierPollTimer = nil
    }

    private func pollModifiers() {
        guard case .tracking(var session) = state, session.isMoving else {
            stopModifierPolling()
            return
        }
        let modifiers = DragModifiers.current
        guard modifiers != session.modifiers else { return }
        session.modifiers = modifiers
        updateZones(&session)
        state = .tracking(session)
    }

    // MARK: - Drop

    private func finish(at point: CGPoint) {
        defer {
            stopModifierPolling()
            state = .idle
            overlay.hide()
        }
        guard case .tracking(var session) = state, session.isMoving else { return }

        // Decide from the state at release, not from the last drag event or poll. This covers
        // pressing Shift or Ctrl just before letting go without moving the mouse.
        session.cursor = point
        session.modifiers = DragModifiers.current
        updateZones(&session)

        let zoneIndices = session.highlighted.zones
        guard let workArea = session.workArea,
              let zoneRect = ZoneSelector.boundingRect(of: zoneIndices, in: session.zones) else { return }

        let target = CGRect(
            x: workArea.quartzFrame.minX + CGFloat(zoneRect.left),
            y: workArea.quartzFrame.minY + CGFloat(zoneRect.top),
            width: CGFloat(zoneRect.width),
            height: CGFloat(zoneRect.height)
        )
        let window = session.window
        log.debug("Snapping to zones \(zoneIndices) at \(target.debugDescription, privacy: .public)")

        // Let the window server finish its own drag handling first. Otherwise the final drag
        // position can land after our move and win.
        DispatchQueue.main.async {
            window.setFrame(target)
        }
    }
}
