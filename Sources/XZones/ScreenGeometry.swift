import AppKit

/// macOS uses two coordinate systems for the same desktop:
///
/// - Cocoa (`NSScreen`, `NSWindow`): origin at the bottom-left of the primary screen, y grows up.
/// - Quartz (`CGEvent.location`, Accessibility API): origin at the top-left of the primary
///   screen, y grows down. This matches Windows and the FancyZones zone math.
///
/// XZones works in Quartz coordinates and converts to Cocoa only to place the overlay window.
enum ScreenGeometry {
    /// The primary screen (the one with the menu bar) is always `NSScreen.screens[0]` and has its
    /// Cocoa origin at (0, 0), so its height is the flip axis between both systems.
    private static var primaryScreenHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    /// The conversion is its own inverse, so it works in both directions.
    static func flip(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: primaryScreenHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    static func screen(containingQuartzPoint point: CGPoint) -> NSScreen? {
        NSScreen.screens.first { flip($0.frame).contains(point) }
    }
}

/// The usable part of a screen (without menu bar and Dock), FancyZones' "work area".
struct WorkArea: Equatable {
    let screenID: String
    let screenName: String
    /// Top-left origin, for zone math and the Accessibility API.
    let quartzFrame: CGRect
    /// Bottom-left origin, for placing AppKit windows.
    let cocoaFrame: CGRect

    var width: Int { Int(quartzFrame.width.rounded()) }
    var height: Int { Int(quartzFrame.height.rounded()) }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    /// `CGDirectDisplayID` can change between reboots or reconnects. The display UUID stays the
    /// same for a given monitor, so per-screen layouts survive restarts.
    var stableID: String {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else {
            return "display-\(displayID)"
        }
        return CFUUIDCreateString(nil, uuid) as String
    }

    var workArea: WorkArea {
        WorkArea(
            screenID: stableID,
            screenName: localizedName,
            quartzFrame: ScreenGeometry.flip(visibleFrame),
            cocoaFrame: visibleFrame
        )
    }
}
