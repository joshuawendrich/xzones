// Portions of this file are derived from Microsoft PowerToys (FancyZones),
// Copyright (c) Microsoft Corporation, licensed under the MIT License.
// See THIRD_PARTY_NOTICES.md for the full license text.

/// Port of PowerToys FancyZonesLib/LayoutConfigurator.cpp.
///
/// All math is integer math on purpose: FancyZones distributes rounding remainders so that the
/// zone sizes add up exactly to the work area, and Swift's `Int` division truncates toward zero
/// like C++ `long` division, so the results match FancyZones pixel for pixel.
public enum LayoutConfigurator {
    static let multiplier = 10_000

    /// Zones for `settings`, relative to the top-left corner of a work area of the given size.
    /// Returns an empty array for invalid input, like FancyZones does.
    public static func zones(for settings: LayoutSettings, workAreaWidth: Int, workAreaHeight: Int) -> [Zone] {
        guard workAreaWidth > 0, workAreaHeight > 0, settings.zoneCount >= 0 else { return [] }
        let spacing = settings.effectiveSpacing
        let count = settings.zoneCount

        switch settings.type {
        case .blank:
            return []
        case .focus:
            return focus(width: workAreaWidth, height: workAreaHeight, zoneCount: count)
        case .columns:
            return columns(width: workAreaWidth, height: workAreaHeight, zoneCount: count, spacing: spacing)
        case .rows:
            return rows(width: workAreaWidth, height: workAreaHeight, zoneCount: count, spacing: spacing)
        case .grid:
            return grid(width: workAreaWidth, height: workAreaHeight, zoneCount: count, spacing: spacing)
        case .priorityGrid:
            return priorityGrid(width: workAreaWidth, height: workAreaHeight, zoneCount: count, spacing: spacing)
        }
    }

    // MARK: - Templates

    static func focus(width: Int, height: Int, zoneCount: Int) -> [Zone] {
        var rect = ZoneRect(left: 100, top: 100, right: 100 + Int(Double(width) * 0.4), bottom: 100 + Int(Double(height) * 0.4))
        let increment = zoneCount <= 1 ? 0 : 50
        var zones: [Zone] = []
        for index in 0..<zoneCount {
            guard rect.isValid else { return [] }
            zones.append(Zone(index: index, rect: rect))
            rect = rect.offsetBy(dx: increment, dy: increment)
        }
        return zones
    }

    static func rows(width: Int, height: Int, zoneCount: Int, spacing: Int) -> [Zone] {
        guard zoneCount > 0 else { return [] }
        let totalWidth = width - spacing * 2
        let totalHeight = height - spacing * (zoneCount + 1)
        var top = spacing
        var zones: [Zone] = []
        for index in 0..<zoneCount {
            // Not totalHeight / zoneCount: this form makes the sizes sum exactly to totalHeight.
            let bottom = top + (index + 1) * totalHeight / zoneCount - index * totalHeight / zoneCount
            let rect = ZoneRect(left: spacing, top: top, right: totalWidth + spacing, bottom: bottom)
            guard rect.isValid else { return [] }
            zones.append(Zone(index: index, rect: rect))
            top = bottom + spacing
        }
        return zones
    }

    static func columns(width: Int, height: Int, zoneCount: Int, spacing: Int) -> [Zone] {
        guard zoneCount > 0 else { return [] }
        let totalWidth = width - spacing * (zoneCount + 1)
        let totalHeight = height - spacing * 2
        var left = spacing
        var zones: [Zone] = []
        for index in 0..<zoneCount {
            let right = left + (index + 1) * totalWidth / zoneCount - index * totalWidth / zoneCount
            let rect = ZoneRect(left: left, top: spacing, right: right, bottom: totalHeight + spacing)
            guard rect.isValid else { return [] }
            zones.append(Zone(index: index, rect: rect))
            left = right + spacing
        }
        return zones
    }

    static func grid(width: Int, height: Int, zoneCount: Int, spacing: Int) -> [Zone] {
        guard zoneCount > 0 else { return [] }

        // Pick rows ≈ sqrt(zoneCount), then enough columns to fit every zone.
        var rows = 1
        while zoneCount / rows >= rows {
            rows += 1
        }
        rows -= 1
        var columns = zoneCount / rows
        if zoneCount % rows != 0 {
            columns += 1
        }

        let rowsPercents = (0..<rows).map { multiplier * ($0 + 1) / rows - multiplier * $0 / rows }
        let columnsPercents = (0..<columns).map { multiplier * ($0 + 1) / columns - multiplier * $0 / columns }

        // Cells are numbered row by row. When the grid has more cells than zones, the last
        // zone stretches over the remaining cells.
        var cellChildMap = Array(repeating: Array(repeating: 0, count: columns), count: rows)
        var index = 0
        for row in 0..<rows {
            for col in 0..<columns {
                cellChildMap[row][col] = index
                index += 1
                if index == zoneCount {
                    index -= 1
                }
            }
        }

        let info = GridLayoutInfo(rowsPercents: rowsPercents, columnsPercents: columnsPercents, cellChildMap: cellChildMap)
        return calculateGridZones(width: width, height: height, info: info, spacing: spacing)
    }

    static func priorityGrid(width: Int, height: Int, zoneCount: Int, spacing: Int) -> [Zone] {
        guard zoneCount > 0 else { return [] }
        // Hand-designed layouts exist up to 11 zones. Above that, Priority Grid equals Grid.
        if zoneCount <= GridLayoutInfo.priorityGridLayouts.count {
            return calculateGridZones(width: width, height: height, info: GridLayoutInfo.priorityGridLayouts[zoneCount - 1], spacing: spacing)
        }
        return grid(width: width, height: height, zoneCount: zoneCount, spacing: spacing)
    }

    // MARK: - Grid calculation

    /// Port of `CalculateGridZones`. A zone that occupies several neighbouring cells of
    /// `cellChildMap` becomes one rectangle spanning all of them.
    static func calculateGridZones(width: Int, height: Int, info: GridLayoutInfo, spacing: Int) -> [Zone] {
        struct Extent {
            var start: Int
            var end: Int
        }

        func extents(_ percents: [Int], total: Int) -> [Extent] {
            var running = 0
            return percents.map { percent in
                let start = running * total / multiplier
                running += percent
                return Extent(start: start, end: running * total / multiplier)
            }
        }

        let rowInfo = extents(info.rowsPercents, total: height)
        let columnInfo = extents(info.columnsPercents, total: width)
        let map = info.cellChildMap
        let rows = info.rows
        let columns = info.columns

        var zones: [Zone] = []
        var seen = Set<Int>()

        for row in 0..<rows {
            for col in 0..<columns {
                let i = map[row][col]
                // Only the top-left cell of a zone creates it.
                guard (row == 0 || map[row - 1][col] != i) && (col == 0 || map[row][col - 1] != i) else { continue }

                var maxRow = row
                while maxRow + 1 < rows && map[maxRow + 1][col] == i {
                    maxRow += 1
                }
                var maxCol = col
                while maxCol + 1 < columns && map[row][maxCol + 1] == i {
                    maxCol += 1
                }

                // Full spacing on the outer edges, half spacing on each side of an inner edge.
                let top = rowInfo[row].start + (row == 0 ? spacing : spacing / 2)
                let bottom = rowInfo[maxRow].end - (maxRow == rows - 1 ? spacing : spacing / 2)
                let left = columnInfo[col].start + (col == 0 ? spacing : spacing / 2)
                let right = columnInfo[maxCol].end - (maxCol == columns - 1 ? spacing : spacing / 2)

                let rect = ZoneRect(left: left, top: top, right: right, bottom: bottom)
                // FancyZones rejects the whole layout if any zone is invalid or duplicated.
                guard rect.isValid, seen.insert(i).inserted else { return [] }
                zones.append(Zone(index: i, rect: rect))
            }
        }

        // FancyZones stores zones in a std::map keyed by index, so they iterate in index order.
        return zones.sorted { $0.index < $1.index }
    }
}

/// Port of `FancyZonesDataTypes::GridLayoutInfo`. Percent values are in 1/100 of a percent
/// (10000 = 100 %). `cellChildMap[row][col]` is the zone index that owns that cell.
struct GridLayoutInfo: Sendable {
    let rowsPercents: [Int]
    let columnsPercents: [Int]
    let cellChildMap: [[Int]]

    var rows: Int { rowsPercents.count }
    var columns: Int { columnsPercents.count }

    /// `predefinedPriorityGridLayouts` from LayoutConfigurator.cpp, for 1...11 zones.
    static let priorityGridLayouts: [GridLayoutInfo] = [
        GridLayoutInfo(rowsPercents: [10000], columnsPercents: [10000], cellChildMap: [[0]]),
        GridLayoutInfo(rowsPercents: [10000], columnsPercents: [6667, 3333], cellChildMap: [[0, 1]]),
        GridLayoutInfo(rowsPercents: [10000], columnsPercents: [2500, 5000, 2500], cellChildMap: [[0, 1, 2]]),
        GridLayoutInfo(rowsPercents: [5000, 5000], columnsPercents: [2500, 5000, 2500],
                       cellChildMap: [[0, 1, 2], [0, 1, 3]]),
        GridLayoutInfo(rowsPercents: [5000, 5000], columnsPercents: [2500, 5000, 2500],
                       cellChildMap: [[0, 1, 2], [3, 1, 4]]),
        GridLayoutInfo(rowsPercents: [3333, 3334, 3333], columnsPercents: [2500, 5000, 2500],
                       cellChildMap: [[0, 1, 2], [0, 1, 3], [4, 1, 5]]),
        GridLayoutInfo(rowsPercents: [3333, 3334, 3333], columnsPercents: [2500, 5000, 2500],
                       cellChildMap: [[0, 1, 2], [3, 1, 4], [5, 1, 6]]),
        GridLayoutInfo(rowsPercents: [3333, 3334, 3333], columnsPercents: [2500, 2500, 2500, 2500],
                       cellChildMap: [[0, 1, 2, 3], [4, 1, 2, 5], [6, 1, 2, 7]]),
        GridLayoutInfo(rowsPercents: [3333, 3334, 3333], columnsPercents: [2500, 2500, 2500, 2500],
                       cellChildMap: [[0, 1, 2, 3], [4, 1, 2, 5], [6, 1, 7, 8]]),
        GridLayoutInfo(rowsPercents: [3333, 3334, 3333], columnsPercents: [2500, 2500, 2500, 2500],
                       cellChildMap: [[0, 1, 2, 3], [4, 1, 5, 6], [7, 1, 8, 9]]),
        GridLayoutInfo(rowsPercents: [3333, 3334, 3333], columnsPercents: [2500, 2500, 2500, 2500],
                       cellChildMap: [[0, 1, 2, 3], [4, 1, 5, 6], [7, 8, 9, 10]]),
    ]
}
