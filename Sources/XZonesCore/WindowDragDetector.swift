import CoreGraphics

/// A window as the window server reports it. `frame` uses top-left-origin screen coordinates,
/// the same as mouse events and the Accessibility API.
public struct ServerWindow: Equatable, Sendable {
    public let id: UInt32
    public let pid: Int32
    public let frame: CGRect

    public init(id: UInt32, pid: Int32, frame: CGRect) {
        self.id = id
        self.pid = pid
        self.frame = frame
    }
}

/// Decides whether the current mouse drag is moving a window.
///
/// macOS has no "window drag started" event (FancyZones gets EVENT_SYSTEM_MOVESIZESTART on
/// Windows), so this watches the frame of the window that was under the cursor at mouse down:
///
///     idle ──mouse down──▶ watching ──origin changed──▶ moving
///                             │
///                             └──size changed, window gone, or no window──▶ notMoving
///
/// The frames come from the window server, which is the process that moves windows. They are
/// never stale, so no timing heuristics are needed. A text selection simply stays in `watching`.
public struct WindowDragDetector: Sendable {
    public enum Phase: Equatable, Sendable {
        case idle
        /// Mouse is down on this window (frame at mouse down); it hasn't moved yet.
        case watching(ServerWindow)
        /// The window follows the cursor. Stays until the mouse is released.
        case moving(ServerWindow)
        /// Nothing to snap until the mouse is released: no window, a resize, or the window closed.
        case notMoving
    }

    public private(set) var phase: Phase = .idle

    public init() {}

    public var movingWindow: ServerWindow? {
        if case .moving(let window) = phase { window } else { nil }
    }

    public mutating func mouseDown(on window: ServerWindow?) {
        phase = window.map(Phase.watching) ?? .notMoving
    }

    /// Call on every drag event and poll tick while the button is down.
    /// - Parameters:
    ///   - windowAt: the frontmost normal window at a point.
    ///   - frameOf: the current frame of a window, or nil if it no longer exists.
    public mutating func update(
        cursor: CGPoint,
        windowAt: (CGPoint) -> ServerWindow?,
        frameOf: (UInt32) -> CGRect?
    ) {
        switch phase {
        case .idle:
            // A drag without a mouse down means the mouse-down event was lost, e.g. while macOS
            // had the event tap disabled. The dragged window follows the cursor, so it is the
            // window under the cursor now. Its next move is detected as usual.
            mouseDown(on: windowAt(cursor))
        case .watching(let window):
            guard let frame = frameOf(window.id) else {
                phase = .notMoving
                return
            }
            if frame.size != window.frame.size {
                phase = .notMoving // Resizing. FancyZones doesn't snap on resize either.
            } else if frame.origin != window.frame.origin {
                phase = .moving(window)
            }
        case .moving, .notMoving:
            break
        }
    }

    public mutating func reset() {
        phase = .idle
    }
}
