// Portions of this file are derived from Microsoft PowerToys (FancyZones),
// Copyright (c) Microsoft Corporation, licensed under the MIT License.
// See THIRD_PARTY_NOTICES.md for the full license text.

/// The zones highlighted during a drag. Port of FancyZonesLib/HighlightedZones.cpp.
///
/// With "select many zones" active (Ctrl held), the zones under the cursor when it became active
/// are the anchor. After that, the selection is every zone inside the rectangle spanning the anchor
/// and the zones under the cursor (see `ZoneSelector.combinedZoneRange`). Without it, the
/// selection is just the zones under the cursor.
public struct HighlightedZones: Equatable, Sendable {
    public private(set) var zones: [Int] = []
    private var initialZones: [Int] = []

    public init() {}

    public var isEmpty: Bool { zones.isEmpty }

    /// Returns true if the selection changed, i.e. the overlay needs a redraw.
    @discardableResult
    public mutating func update(
        point: (x: Int, y: Int),
        layoutZones: [Zone],
        sensitivityRadius: Int,
        selectManyZones: Bool
    ) -> Bool {
        var highlighted = ZoneSelector.zoneIndices(at: point, zones: layoutZones, sensitivityRadius: sensitivityRadius)

        if selectManyZones {
            if initialZones.isEmpty {
                // First update with Ctrl held. If the cursor isn't over a zone yet this stays
                // empty, so the anchor becomes the first zone the cursor reaches. Same as FancyZones.
                initialZones = highlighted
            } else {
                highlighted = ZoneSelector.combinedZoneRange(initial: initialZones, final: highlighted, zones: layoutZones)
            }
        } else {
            initialZones = []
        }

        let changed = highlighted != zones
        zones = highlighted
        return changed
    }

    /// Called when snapping turns on or off, or the drag moves to another screen.
    public mutating func reset() {
        zones = []
        initialZones = []
    }
}
