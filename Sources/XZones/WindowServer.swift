import CoreGraphics
import Foundation
import XZonesCore

/// Window frames straight from the window server, the process that actually moves windows.
///
/// Unlike the Accessibility API this doesn't ask the window's app, so it works even when that
/// app is busy, and the values are never stale. Frames, owner and layer need no permission;
/// only window titles would need Screen Recording, and XZones doesn't read them.
/// Measured cost: about 0.3 ms for all windows, 0.1 ms for one window.
enum WindowServer {
    /// `kCGWindowLayer` of normal app windows. Menus, the Dock, panels and overlays use higher layers.
    private static let normalWindowLayer = 0

    /// The frontmost normal window of another app that contains `point`.
    static func window(at point: CGPoint) -> ServerWindow? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        // The list is ordered front to back, so the first match is the window the user clicked.
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == normalWindowLayer,
                  let window = serverWindow(from: info),
                  window.pid != ownPID,
                  window.frame.contains(point),
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0 else { continue }
            return window
        }
        return nil
    }

    static func frame(of windowID: UInt32) -> CGRect? {
        guard let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]],
              let info = list.first else { return nil }
        return serverWindow(from: info)?.frame
    }

    private static func serverWindow(from info: [String: Any]) -> ServerWindow? {
        guard let id = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
              let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
              let bounds = info[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
        return ServerWindow(id: id, pid: pid, frame: frame)
    }
}
