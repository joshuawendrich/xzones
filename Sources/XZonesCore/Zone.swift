// Portions of this file are derived from Microsoft PowerToys (FancyZones),
// Copyright (c) Microsoft Corporation, licensed under the MIT License.
// See THIRD_PARTY_NOTICES.md for the full license text.

/// A rectangle in integer points with a top-left origin, matching Win32 `RECT` semantics
/// (`right` and `bottom` are exclusive). Using the same representation as FancyZones keeps
/// the ported layout math identical, including its integer rounding.
public struct ZoneRect: Equatable, Hashable, Sendable {
    public var left: Int
    public var top: Int
    public var right: Int
    public var bottom: Int

    public init(left: Int, top: Int, right: Int, bottom: Int) {
        self.left = left
        self.top = top
        self.right = right
        self.bottom = bottom
    }

    public var width: Int { right - left }
    public var height: Int { bottom - top }
    public var area: Int { max(width, 0) * max(height, 0) }

    /// Same rule as `Zone::isValid` in FancyZonesLib/Zone.cpp.
    public var isValid: Bool { width >= 0 && height >= 0 }

    public func offsetBy(dx: Int, dy: Int) -> ZoneRect {
        ZoneRect(left: left + dx, top: top + dy, right: right + dx, bottom: bottom + dy)
    }

    /// Smallest rectangle containing both rectangles.
    public func union(_ other: ZoneRect) -> ZoneRect {
        ZoneRect(
            left: min(left, other.left),
            top: min(top, other.top),
            right: max(right, other.right),
            bottom: max(bottom, other.bottom)
        )
    }
}

public struct Zone: Equatable, Sendable {
    public let index: Int
    /// Relative to the top-left corner of the work area the zone belongs to.
    public let rect: ZoneRect

    public init(index: Int, rect: ZoneRect) {
        self.index = index
        self.rect = rect
    }
}
