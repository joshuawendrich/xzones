# XZones

A macOS window manager inspired by [FancyZones](https://learn.microsoft.com/windows/powertoys/fancyzones)
from Microsoft PowerToys: hold **Shift** while dragging a window, and it snaps into a zone of the
screen's layout.

XZones is an independent project and is not affiliated with, endorsed by, or sponsored by Microsoft.

## Build and run

Requires macOS 14+ and Xcode (Swift 6).

```sh
swift test                 # zone math tests (ported from FancyZones' Layout.Spec.cpp)
scripts/build-app.sh       # builds and signs build/XZones.app
open build/XZones.app
```

On first launch, macOS asks for Accessibility access. Enable XZones under
**System Settings → Privacy & Security → Accessibility**. The app starts working within a second,
with no restart needed.

## Use

- Drag a window by its title bar and hold **Shift**. The zones appear. Release the mouse over a zone to snap.
- Release in the gap between two zones to span both.
- Also hold **Control** to select several zones: the zone under the cursor when you press Control is
  the anchor, and moving the cursor selects every zone in the rectangle between it and the anchor.
  Press Control after the drag has started; Control-click at the start of a drag is a right-click on macOS.
- The menu-bar icon sets the layout per screen: template, number of zones, and spacing.

Layouts are stored in `~/Library/Application Support/XZones/layouts.json`.
Logs: `log stream --predicate 'subsystem == "com.joshuawendrich.xzones"' --level debug`.

## Structure

| Path | Role | FancyZones counterpart |
|---|---|---|
| `Sources/XZonesCore/LayoutConfigurator.swift` | Zone rectangles for each template | `LayoutConfigurator.cpp` |
| `Sources/XZonesCore/ZoneSelector.swift` | Which zones the cursor selects | `Layout::ZonesFromPoint`, `GetCombinedZoneRange` |
| `Sources/XZonesCore/HighlightedZones.swift` | Selection during a drag, Ctrl anchor | `HighlightedZones.cpp` |
| `Sources/XZones/MouseEventTap.swift` | System-wide mouse events | `SetWinEventHook` in `FancyZonesApp.cpp` |
| `Sources/XZonesCore/WindowDragDetector.swift` | Is the current drag moving a window? | `EVENT_SYSTEM_MOVESIZESTART` |
| `Sources/XZones/WindowServer.swift` | Window frames from the window server | `GetWindowRect` |
| `Sources/XZones/DragSnapController.swift` | Shows zones while moving + Shift, snaps on drop | `WindowMouseSnap.cpp` |
| `Sources/XZones/AXWindow.swift` | Moves other apps' windows | `SetWindowPos` |
| `Sources/XZones/ZoneOverlay.swift` | Zone preview while dragging | `ZonesOverlay.cpp` |
| `Sources/XZones/LayoutStore.swift` | Per-screen layout persistence | `AppliedLayouts.cpp` |

## License

Copyright © 2026 Joshua Wendrich. All rights reserved, see [LICENSE](LICENSE).

Parts of XZones are derived from Microsoft PowerToys, which is licensed under the MIT License.
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) lists those parts and contains the license text.
The build script copies it into the app, where it appears under **About XZones**.

## Not yet implemented

Custom layouts and the editor, keyboard snapping, middle-click to select several zones, restoring a
window's size when it leaves a zone, per-Space layouts, and launch at login.
