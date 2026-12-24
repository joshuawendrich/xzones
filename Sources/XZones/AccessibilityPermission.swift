import AppKit
import ApplicationServices

/// Moving other apps' windows and installing an event tap both require the user to add XZones
/// under System Settings > Privacy & Security > Accessibility. macOS stores this grant per code
/// signature, which is why the build script signs with a stable identity.
enum AccessibilityPermission {
    static var isGranted: Bool {
        AXIsProcessTrusted()
    }

    /// Shows the system prompt that links to the Accessibility settings.
    /// The string is the value of `kAXTrustedCheckOptionPrompt`.
    static func requestWithPrompt() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
