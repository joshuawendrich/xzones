// Portions of this file are derived from Microsoft PowerToys (FancyZones),
// Copyright (c) Microsoft Corporation, licensed under the MIT License.
// See THIRD_PARTY_NOTICES.md for the full license text.

/// Port of `Layout::ZonesFromPoint` in FancyZonesLib/Layout.cpp: decides which zones the
/// cursor selects while dragging.
public enum ZoneSelector {
    /// Returns the indices of the zones under `point` (relative to the work area).
    ///
    /// - A zone counts as "captured" if the point lies within `sensitivityRadius` of it.
    /// - If the point sits in the gap between neighbouring zones, all of them are returned and
    ///   the window spans them. This is FancyZones' "drop in the gap" behaviour.
    /// - If captured zones really overlap (possible with Focus), the smallest one wins. That is
    ///   FancyZones' default `OverlappingZonesAlgorithm::Smallest`.
    public static func zoneIndices(at point: (x: Int, y: Int), zones: [Zone], sensitivityRadius radius: Int) -> [Int] {
        var captured: [Zone] = []
        var strictlyCapturedCount = 0

        for zone in zones {
            let r = zone.rect
            if r.left - radius <= point.x && point.x <= r.right + radius &&
                r.top - radius <= point.y && point.y <= r.bottom + radius {
                captured.append(zone)
            }
            if r.left <= point.x && point.x < r.right && r.top <= point.y && point.y < r.bottom {
                strictlyCapturedCount += 1
            }
        }

        // Near a single zone but not inside it (e.g. the outer screen margin): select nothing.
        if captured.count == 1 && strictlyCapturedCount == 0 {
            return []
        }

        if hasRealOverlap(captured, radius: radius) {
            // Ties keep the first zone, like ZoneSelectPriority's strict `<` comparison.
            guard var chosen = captured.first else { return [] }
            for zone in captured.dropFirst() where zone.rect.area < chosen.rect.area {
                chosen = zone
            }
            return [chosen.index]
        }

        return captured.map(\.index)
    }

    /// Port of `Layout::GetCombinedZoneRange`: all zones that lie completely inside the bounding
    /// rectangle of `initial` and `final`. In a grid this fills in the zones between the anchor
    /// and the cursor, so the selection is always a rectangle.
    public static func combinedZoneRange(initial: [Int], final: [Int], zones: [Zone]) -> [Int] {
        // std::set_union of two sorted index sets.
        let combined = Set(initial).union(final).sorted()
        guard let bounds = boundingRect(of: combined, in: zones) else { return [] }
        return zones
            .filter { zone in
                let r = zone.rect
                return bounds.left <= r.left && r.right <= bounds.right && bounds.top <= r.top && r.bottom <= bounds.bottom
            }
            .map(\.index)
    }

    /// Bounding rectangle of the selected zones, i.e. where the window should go.
    public static func boundingRect(of indices: [Int], in zones: [Zone]) -> ZoneRect? {
        let rects = zones.filter { indices.contains($0.index) }.map(\.rect)
        guard let first = rects.first else { return nil }
        return rects.dropFirst().reduce(first) { $0.union($1) }
    }

    /// Two zones "overlap" only if their intersection is larger than the sensitivity radius in both
    /// directions. Zones that merely touch through the radius are neighbours, not overlaps.
    private static func hasRealOverlap(_ zones: [Zone], radius: Int) -> Bool {
        for i in zones.indices {
            for j in zones.indices where j > i {
                let a = zones[i].rect
                let b = zones[j].rect
                if max(a.top, b.top) + radius < min(a.bottom, b.bottom) &&
                    max(a.left, b.left) + radius < min(a.right, b.right) {
                    return true
                }
            }
        }
        return false
    }
}
