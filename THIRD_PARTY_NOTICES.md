# Third-Party Notices

XZones contains code derived from third-party software. The original copyright notices and
licenses are reproduced below, as those licenses require.

XZones is not affiliated with, endorsed by, or sponsored by Microsoft Corporation.
Microsoft, PowerToys and FancyZones are names of Microsoft Corporation and may be its trademarks.

---

## Microsoft PowerToys (FancyZones)

- Source: https://github.com/microsoft/PowerToys
- Used in XZones: the zone layout calculations for the built-in templates (including the
  Priority Grid tables), zone selection under the cursor, multi-zone selection, default layout
  values and zone colors, and expected values in the unit tests. These parts were ported from C++
  to Swift.
- Derived files:
  - `Sources/XZonesCore/LayoutConfigurator.swift` (from `FancyZonesLib/LayoutConfigurator.cpp`)
  - `Sources/XZonesCore/ZoneSelector.swift` (from `FancyZonesLib/Layout.cpp`)
  - `Sources/XZonesCore/HighlightedZones.swift` (from `FancyZonesLib/HighlightedZones.cpp`)
  - `Sources/XZonesCore/LayoutSettings.swift` (from `FancyZonesLib/FancyZonesDataTypes.h`, `FancyZonesData/LayoutDefaults.h`)
  - `Sources/XZonesCore/Zone.swift` (from `FancyZonesLib/Zone.cpp`)
  - `Sources/XZones/ZoneOverlay.swift` (default colors from `FancyZonesLib/Settings.h`)
  - `Tests/XZonesCoreTests/*` (test cases from `FancyZonesTests/UnitTests/Layout.Spec.cpp`)

```
The MIT License

Copyright (c) Microsoft Corporation. All rights reserved.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```
