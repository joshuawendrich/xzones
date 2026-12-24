import AppKit
import os

/// The modifier keys that matter during a drag, as in FancyZones' DraggingState:
/// Shift shows the zones, Ctrl selects several zones.
struct DragModifiers: Equatable {
    var shift: Bool
    var control: Bool

    init(_ flags: CGEventFlags) {
        shift = flags.contains(.maskShift)
        control = flags.contains(.maskControl)
    }

    /// The keys as they are pressed right now. Unlike keyboard event taps or monitors, this needs
    /// no Input Monitoring permission.
    static var current: DragModifiers {
        DragModifiers(CGEventSource.flagsState(.combinedSessionState))
    }
}

/// Watches left-mouse events system-wide. This replaces FancyZones' `SetWinEventHook` for
/// move/size events, which have no public equivalent on macOS.
///
/// The tap is listen-only: it observes events but can't change or drop them, so a bug here
/// can't break mouse input for the rest of the system.
@MainActor
final class MouseEventTap {
    enum Event {
        case down(CGPoint)
        case dragged(CGPoint, DragModifiers)
        case up(CGPoint)
    }

    var handler: ((Event) -> Void)?

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private let log = Logger(subsystem: "com.joshuawendrich.xzones", category: "EventTap")

    var isRunning: Bool { tap != nil }

    /// Fails while the app doesn't have Accessibility permission.
    @discardableResult
    func start() -> Bool {
        guard tap == nil else { return true }

        let types: [CGEventType] = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }

        // A C function pointer can't capture context, so `self` travels through `userInfo`.
        // passUnretained is safe because this object lives as long as the app.
        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            if let userInfo {
                let location = event.location
                let modifiers = DragModifiers(event.flags)
                let tap = Unmanaged<MouseEventTap>.fromOpaque(userInfo).takeUnretainedValue()
                // The run loop source is added to the main run loop, so this runs on the main thread.
                MainActor.assumeIsolated {
                    tap.receive(type, location: location, modifiers: modifiers)
                }
            }
            return Unmanaged.passUnretained(event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            log.error("Creating the event tap failed. Is Accessibility permission granted?")
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        // Common modes keep the tap working while a menu is open or a window is being resized.
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.runLoopSource = source
        log.info("Event tap started")
        return true
    }

    private func receive(_ type: CGEventType, location: CGPoint, modifiers: DragModifiers) {
        switch type {
        case .leftMouseDown:
            handler?(.down(location))
        case .leftMouseDragged:
            handler?(.dragged(location, modifiers))
        case .leftMouseUp:
            handler?(.up(location))
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // macOS turns off taps whose callbacks are too slow. Without this the app would
            // silently stop working after one slow Accessibility call.
            log.notice("Event tap was disabled by the system, re-enabling")
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        default:
            break
        }
    }
}
