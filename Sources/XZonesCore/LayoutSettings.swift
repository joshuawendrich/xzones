// Portions of this file are derived from Microsoft PowerToys (FancyZones),
// Copyright (c) Microsoft Corporation, licensed under the MIT License.
// See THIRD_PARTY_NOTICES.md for the full license text.

/// Built-in layout templates. Mirrors `ZoneSetLayoutType` in FancyZonesDataTypes.h
/// (custom layouts are not part of the MVP).
public enum LayoutType: String, Codable, CaseIterable, Sendable {
    case blank
    case focus
    case columns
    case rows
    case grid
    case priorityGrid

    public var displayName: String {
        switch self {
        case .blank: "No Layout"
        case .focus: "Focus"
        case .columns: "Columns"
        case .rows: "Rows"
        case .grid: "Grid"
        case .priorityGrid: "Priority Grid"
        }
    }

    /// Blank has no zones and Focus uses a fixed cascade, so a zone count only matters for the others.
    public var usesZoneCount: Bool {
        self != .blank
    }
}

public struct LayoutSettings: Codable, Equatable, Sendable {
    public var type: LayoutType
    public var zoneCount: Int
    public var showSpacing: Bool
    public var spacing: Int
    public var sensitivityRadius: Int

    public init(type: LayoutType, zoneCount: Int, showSpacing: Bool, spacing: Int, sensitivityRadius: Int) {
        self.type = type
        self.zoneCount = zoneCount
        self.showSpacing = showSpacing
        self.spacing = spacing
        self.sensitivityRadius = sensitivityRadius
    }

    /// Zone counts offered in the menu. Above 11, Priority Grid falls back to Grid; 32 and 64 are
    /// mainly useful as Grid (5 x 7 and 8 x 8). Counts that don't fit a screen produce no zones.
    public static let zoneCountOptions: [Int] = Array(1...16) + [32, 64]

    /// Same defaults as FancyZonesData/LayoutDefaults.h.
    public static let `default` = LayoutSettings(
        type: .priorityGrid,
        zoneCount: 3,
        showSpacing: true,
        spacing: 16,
        sensitivityRadius: 20
    )

    public var effectiveSpacing: Int { showSpacing ? spacing : 0 }
}
