// Portions of this file are derived from Microsoft PowerToys (FancyZones),
// Copyright (c) Microsoft Corporation, licensed under the MIT License.
// See THIRD_PARTY_NOTICES.md for the full license text.

import Testing
@testable import XZonesCore

/// Behaviour of FancyZones' HighlightedZones and Layout::GetCombinedZoneRange. FancyZones has no
/// unit tests for these, so the expectations follow the C++ code directly.
struct HighlightedZonesTests {
    /// 3 x 3 grid of 100 x 100 zones without spacing:
    ///     0 1 2
    ///     3 4 5
    ///     6 7 8
    private let grid: [Zone] = LayoutConfigurator.zones(
        for: LayoutSettings(type: .grid, zoneCount: 9, showSpacing: false, spacing: 0, sensitivityRadius: 20),
        workAreaWidth: 300,
        workAreaHeight: 300
    )

    private func center(ofZone index: Int) -> (x: Int, y: Int) {
        (x: (index % 3) * 100 + 50, y: (index / 3) * 100 + 50)
    }

    private func update(_ highlighted: inout HighlightedZones, zone: Int, ctrl: Bool) {
        highlighted.update(point: center(ofZone: zone), layoutZones: grid, sensitivityRadius: 20, selectManyZones: ctrl)
    }

    @Test func gridIsAsExpected() {
        #expect(grid.count == 9)
        // Grid splits 10000 into 3333/3333/3334, so the middle zone spans 99..<199.
        #expect(grid[4].rect == ZoneRect(left: 99, top: 99, right: 199, bottom: 199))
    }

    @Test func withoutCtrlFollowsTheCursor() {
        var highlighted = HighlightedZones()
        update(&highlighted, zone: 0, ctrl: false)
        #expect(highlighted.zones == [0])
        update(&highlighted, zone: 8, ctrl: false)
        #expect(highlighted.zones == [8])
    }

    @Test func ctrlSelectsTheRectangleBetweenAnchorAndCursor() {
        var highlighted = HighlightedZones()
        update(&highlighted, zone: 0, ctrl: true) // anchor
        #expect(highlighted.zones == [0])
        update(&highlighted, zone: 4, ctrl: true)
        #expect(highlighted.zones == [0, 1, 3, 4])
        update(&highlighted, zone: 2, ctrl: true)
        #expect(highlighted.zones == [0, 1, 2])
        update(&highlighted, zone: 8, ctrl: true)
        #expect(highlighted.zones == Array(0..<9))
    }

    @Test func anchorStaysWhileTheCursorMovesBack() {
        var highlighted = HighlightedZones()
        update(&highlighted, zone: 4, ctrl: true) // anchor in the middle
        update(&highlighted, zone: 8, ctrl: true)
        #expect(highlighted.zones == [4, 5, 7, 8])
        update(&highlighted, zone: 0, ctrl: true)
        #expect(highlighted.zones == [0, 1, 3, 4])
    }

    @Test func releasingCtrlDropsTheAnchor() {
        var highlighted = HighlightedZones()
        update(&highlighted, zone: 0, ctrl: true)
        update(&highlighted, zone: 4, ctrl: true)
        update(&highlighted, zone: 4, ctrl: false)
        #expect(highlighted.zones == [4])
        // Pressing Ctrl again anchors at the current zone, not the old one.
        update(&highlighted, zone: 4, ctrl: true)
        update(&highlighted, zone: 5, ctrl: true)
        #expect(highlighted.zones == [4, 5])
    }

    @Test func ctrlOutsideAnyZoneAnchorsOnTheFirstZoneReached() {
        var highlighted = HighlightedZones()
        highlighted.update(point: (x: 500, y: 500), layoutZones: grid, sensitivityRadius: 20, selectManyZones: true)
        #expect(highlighted.isEmpty)
        update(&highlighted, zone: 1, ctrl: true)
        #expect(highlighted.zones == [1])
        update(&highlighted, zone: 7, ctrl: true)
        #expect(highlighted.zones == [1, 4, 7])
    }

    @Test func cursorLeavingTheZonesKeepsTheAnchorRange() {
        var highlighted = HighlightedZones()
        update(&highlighted, zone: 0, ctrl: true)
        update(&highlighted, zone: 1, ctrl: true)
        highlighted.update(point: (x: 500, y: 500), layoutZones: grid, sensitivityRadius: 20, selectManyZones: true)
        // GetCombinedZoneRange(initial, {}) is just the anchor's range.
        #expect(highlighted.zones == [0])
    }

    @Test func resetClearsSelectionAndAnchor() {
        var highlighted = HighlightedZones()
        update(&highlighted, zone: 0, ctrl: true)
        update(&highlighted, zone: 4, ctrl: true)
        highlighted.reset()
        #expect(highlighted.isEmpty)
        update(&highlighted, zone: 8, ctrl: true)
        #expect(highlighted.zones == [8])
    }

    @Test func updateReportsWhetherTheSelectionChanged() {
        var highlighted = HighlightedZones()
        let first = highlighted.update(point: center(ofZone: 0), layoutZones: grid, sensitivityRadius: 20, selectManyZones: false)
        let second = highlighted.update(point: center(ofZone: 0), layoutZones: grid, sensitivityRadius: 20, selectManyZones: false)
        #expect(first)
        #expect(!second)
    }

    @Test func combinedRangeExcludesZonesOnlyPartlyInside() {
        // Priority Grid with 4 zones: zone 1 spans both rows in the middle column.
        //     0 1 2
        //     0 1 3
        let zones = LayoutConfigurator.zones(
            for: LayoutSettings(type: .priorityGrid, zoneCount: 4, showSpacing: false, spacing: 0, sensitivityRadius: 20),
            workAreaWidth: 400,
            workAreaHeight: 200
        )
        #expect(ZoneSelector.combinedZoneRange(initial: [2], final: [3], zones: zones) == [2, 3])
        #expect(ZoneSelector.combinedZoneRange(initial: [0], final: [1], zones: zones) == [0, 1])
        // The rectangle from zone 0 to zone 2 covers the whole screen, so zone 3 is included too.
        #expect(ZoneSelector.combinedZoneRange(initial: [0], final: [2], zones: zones) == [0, 1, 2, 3])
    }
}
