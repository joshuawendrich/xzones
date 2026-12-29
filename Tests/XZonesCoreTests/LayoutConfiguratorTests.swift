// Portions of this file are derived from Microsoft PowerToys (FancyZones),
// Copyright (c) Microsoft Corporation, licensed under the MIT License.
// See THIRD_PARTY_NOTICES.md for the full license text.

import Testing
@testable import XZonesCore

/// Expected values are taken from PowerToys FancyZonesTests/UnitTests/Layout.Spec.cpp where
/// available, so these tests check that the port matches FancyZones, not just itself.
struct LayoutConfiguratorTests {
    private func settings(_ type: LayoutType, count: Int, spacing: Int) -> LayoutSettings {
        LayoutSettings(type: type, zoneCount: count, showSpacing: true, spacing: spacing, sensitivityRadius: 20)
    }

    // Layout.Spec.cpp: PriorityGridElevenZonesUsesPredefinedLayout
    @Test func priorityGridElevenZonesUsesPredefinedLayout() {
        let zones = LayoutConfigurator.zones(for: settings(.priorityGrid, count: 11, spacing: 0), workAreaWidth: 10000, workAreaHeight: 10000)
        let expected = [
            ZoneRect(left: 0, top: 0, right: 2500, bottom: 3333),
            ZoneRect(left: 2500, top: 0, right: 5000, bottom: 6667),
            ZoneRect(left: 5000, top: 0, right: 7500, bottom: 3333),
            ZoneRect(left: 7500, top: 0, right: 10000, bottom: 3333),
            ZoneRect(left: 0, top: 3333, right: 2500, bottom: 6667),
            ZoneRect(left: 5000, top: 3333, right: 7500, bottom: 6667),
            ZoneRect(left: 7500, top: 3333, right: 10000, bottom: 6667),
            ZoneRect(left: 0, top: 6667, right: 2500, bottom: 10000),
            ZoneRect(left: 2500, top: 6667, right: 5000, bottom: 10000),
            ZoneRect(left: 5000, top: 6667, right: 7500, bottom: 10000),
            ZoneRect(left: 7500, top: 6667, right: 10000, bottom: 10000),
        ]
        #expect(zones.map(\.rect) == expected)
        #expect(zones.map(\.index) == Array(0..<11))
    }

    // Layout.Spec.cpp: PriorityGridTwelveZonesFallsBackToGrid
    @Test func priorityGridTwelveZonesFallsBackToGrid() {
        let priority = LayoutConfigurator.zones(for: settings(.priorityGrid, count: 12, spacing: 17), workAreaWidth: 1920, workAreaHeight: 1080)
        let grid = LayoutConfigurator.zones(for: settings(.grid, count: 12, spacing: 17), workAreaWidth: 1920, workAreaHeight: 1080)
        #expect(priority.count == 12)
        #expect(priority == grid)
    }

    @Test func columnsDistributeRoundingAndKeepSpacing() {
        // 1920 - 4 * 16 = 1856 px to split across 3 columns: 618 + 619 + 619.
        let zones = LayoutConfigurator.zones(for: settings(.columns, count: 3, spacing: 16), workAreaWidth: 1920, workAreaHeight: 1080)
        #expect(zones.map(\.rect) == [
            ZoneRect(left: 16, top: 16, right: 634, bottom: 1064),
            ZoneRect(left: 650, top: 16, right: 1269, bottom: 1064),
            ZoneRect(left: 1285, top: 16, right: 1904, bottom: 1064),
        ])
    }

    @Test func gridWithFiveZonesStretchesLastZone() {
        // 5 zones -> 2 rows x 3 columns. The 6th cell belongs to zone 4.
        // Column percents are 3333/3334/3333, so the second column starts at 3333 * 300 / 10000 = 99.
        let zones = LayoutConfigurator.zones(for: settings(.grid, count: 5, spacing: 0), workAreaWidth: 300, workAreaHeight: 200)
        #expect(zones.count == 5)
        #expect(zones[4].rect == ZoneRect(left: 99, top: 100, right: 300, bottom: 200))
    }

    @Test func blankHasNoZones() {
        #expect(LayoutConfigurator.zones(for: settings(.blank, count: 3, spacing: 16), workAreaWidth: 1920, workAreaHeight: 1080).isEmpty)
    }

    // Layout.Spec.cpp: ValidValues and ZeroSpacing, extended to the menu's maximum and the default spacing.
    @Test(arguments: [(1024, 768), (1280, 720), (1366, 768), (1440, 900), (1920, 1080)], [0, 10, 16])
    func allTemplatesProduceValidZonesInsideWorkArea(size: (Int, Int), spacing: Int) {
        for type in LayoutType.allCases where type != .blank {
            for count in [10, 16] {
                let zones = LayoutConfigurator.zones(for: settings(type, count: count, spacing: spacing), workAreaWidth: size.0, workAreaHeight: size.1)
                #expect(zones.count == count, "\(type) with \(count) zones")
                #expect(zones.map(\.index) == Array(0..<count), "\(type) with \(count) zones")
                for zone in zones {
                    #expect(zone.rect.left >= 0 && zone.rect.top >= 0)
                    #expect(zone.rect.left < zone.rect.right && zone.rect.top < zone.rect.bottom)
                    if type != .focus {
                        #expect(zone.rect.right <= size.0 && zone.rect.bottom <= size.1, "\(type) with \(count) zones")
                    }
                }
            }
        }
    }

    @Test func menuOffersOneToSixteenPlus32And64() {
        #expect(LayoutSettings.zoneCountOptions == Array(1...16) + [32, 64])
    }

    @Test(arguments: [32, 64], [(1280, 775), (1440, 875), (1920, 1055), (2560, 1415)])
    func gridAndPriorityGridFitLargeCountsOnCommonScreens(count: Int, size: (Int, Int)) {
        for type in [LayoutType.grid, .priorityGrid] {
            let zones = LayoutConfigurator.zones(for: settings(type, count: count, spacing: 16), workAreaWidth: size.0, workAreaHeight: size.1)
            #expect(zones.count == count, "\(type) \(count) on \(size)")
            #expect(zones.allSatisfy { $0.rect.right <= size.0 && $0.rect.bottom <= size.1 })
        }
    }

    @Test func gridShapesFor32And64() {
        // 32 -> 5 rows x 7 columns (the last zone stretches over 4 cells), 64 -> 8 x 8.
        let grid32 = LayoutConfigurator.zones(for: settings(.grid, count: 32, spacing: 0), workAreaWidth: 700, workAreaHeight: 500)
        #expect(Set(grid32.map(\.rect.top)).count == 5)
        #expect(Set(grid32.map(\.rect.left)).count == 7)
        // Column 4 starts at 4285 * 700 / 10000 = 299 (integer math, as in FancyZones).
        #expect(grid32.last?.rect == ZoneRect(left: 299, top: 400, right: 700, bottom: 500))

        let grid64 = LayoutConfigurator.zones(for: settings(.grid, count: 64, spacing: 0), workAreaWidth: 800, workAreaHeight: 800)
        #expect(Set(grid64.map(\.rect.width)) == [100])
        #expect(Set(grid64.map(\.rect.height)) == [100])
    }

    @Test func sixtyFourRowsWithSpacingDoNotFit() {
        // 875 - 65 * 16 < 0: no room left for the zones. The menu disables this option.
        #expect(LayoutConfigurator.zones(for: settings(.rows, count: 64, spacing: 16), workAreaWidth: 1440, workAreaHeight: 875).isEmpty)
    }

    @Test func gridWithSixteenZonesIsFourByFour() {
        let zones = LayoutConfigurator.zones(for: settings(.grid, count: 16, spacing: 0), workAreaWidth: 1600, workAreaHeight: 800)
        #expect(Set(zones.map(\.rect.width)) == [400])
        #expect(Set(zones.map(\.rect.height)) == [200])
    }

    // Layout.Spec.cpp: HorizontallyBigSpacing and VerticallyBigSpacing
    @Test func hugeSpacingInvalidatesLayoutExceptFocus() {
        for type in LayoutType.allCases where type != .blank {
            for spacing in [1024, 768] {
                let zones = LayoutConfigurator.zones(for: settings(type, count: 10, spacing: spacing), workAreaWidth: 1024, workAreaHeight: 768)
                #expect(zones.isEmpty == (type != .focus), "\(type) spacing \(spacing)")
            }
        }
    }

    @Test func invalidWorkAreaProducesNoZones() {
        #expect(LayoutConfigurator.zones(for: .default, workAreaWidth: 0, workAreaHeight: 0).isEmpty)
    }
}
