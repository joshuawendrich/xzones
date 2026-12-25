// Portions of this file are derived from Microsoft PowerToys (FancyZones),
// Copyright (c) Microsoft Corporation, licensed under the MIT License.
// See THIRD_PARTY_NOTICES.md for the full license text.

import Testing
@testable import XZonesCore

/// Cases ported from PowerToys FancyZonesTests/UnitTests/Layout.Spec.cpp (radius 33, spacing 17).
struct ZoneSelectorTests {
    private func zones(_ rects: [ZoneRect]) -> [Zone] {
        rects.enumerated().map { Zone(index: $0.offset, rect: $0.element) }
    }

    private func grid4(spacing: Int) -> [Zone] {
        let settings = LayoutSettings(type: .grid, zoneCount: 4, showSpacing: true, spacing: spacing, sensitivityRadius: 33)
        return LayoutConfigurator.zones(for: settings, workAreaWidth: 1920, workAreaHeight: 1080)
    }

    // ZoneFromPointInner
    @Test func pointInsideSelectsOneZone() {
        #expect(ZoneSelector.zoneIndices(at: (1, 1), zones: grid4(spacing: 0), sensitivityRadius: 33) == [0])
    }

    // ZoneFromPointBorder
    @Test func borderPoints() {
        let layout = grid4(spacing: 0)
        #expect(ZoneSelector.zoneIndices(at: (0, 0), zones: layout, sensitivityRadius: 33).count == 1)
        // right/bottom edges are exclusive, so this is near one zone but not inside it.
        #expect(ZoneSelector.zoneIndices(at: (1920, 1080), zones: layout, sensitivityRadius: 33).isEmpty)
    }

    // ZoneFromPointOuter
    @Test func pointOutsideSelectsNothing() {
        #expect(ZoneSelector.zoneIndices(at: (1921, 1080), zones: grid4(spacing: 17), sensitivityRadius: 33).isEmpty)
    }

    // ZoneFromPointOverlapping: the smallest overlapping zone wins.
    @Test func overlappingZonesPickSmallest() {
        let layout = zones([
            ZoneRect(left: 0, top: 0, right: 100, bottom: 100),
            ZoneRect(left: 10, top: 10, right: 90, bottom: 90),
            ZoneRect(left: 10, top: 10, right: 150, bottom: 150),
            ZoneRect(left: 10, top: 10, right: 50, bottom: 50),
        ])
        #expect(ZoneSelector.zoneIndices(at: (50, 50), zones: layout, sensitivityRadius: 33) == [3])
    }

    // ZoneFromPointMultizone: a point on the shared edge selects both neighbours.
    @Test func pointBetweenNeighboursSelectsBoth() {
        let layout = zones([
            ZoneRect(left: 0, top: 0, right: 100, bottom: 100),
            ZoneRect(left: 100, top: 0, right: 200, bottom: 100),
            ZoneRect(left: 0, top: 100, right: 100, bottom: 200),
            ZoneRect(left: 100, top: 100, right: 200, bottom: 200),
        ])
        #expect(ZoneSelector.zoneIndices(at: (50, 100), zones: layout, sensitivityRadius: 33) == [0, 2])
    }

    @Test func boundingRectSpansSelectedZones() {
        let layout = zones([
            ZoneRect(left: 16, top: 16, right: 634, bottom: 1064),
            ZoneRect(left: 650, top: 16, right: 1269, bottom: 1064),
        ])
        #expect(ZoneSelector.boundingRect(of: [0, 1], in: layout) == ZoneRect(left: 16, top: 16, right: 1269, bottom: 1064))
        #expect(ZoneSelector.boundingRect(of: [], in: layout) == nil)
    }
}
