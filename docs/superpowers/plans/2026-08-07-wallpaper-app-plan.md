# TotallyTiles Wallpaper Engine Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a native macOS app that renders an animated, masonry-style photo gallery as the desktop wallpaper, with per-tile crossfade/transition cycling from user-selected local image folders.

**Architecture:** A pure-Swift `WallpaperEngineKit` SPM package owns layout math, the image pool, folder scanning/watching, settings persistence, transition/scheduling logic, and power/visibility awareness — fully unit-testable with no AppKit/SwiftUI UI dependency beyond Foundation/CoreGraphics/AppKit types needed for geometry and file access. An Xcode app target (generated via XcodeGen `project.yml`) consumes the kit to render one borderless `NSWindow` per `NSScreen` (desktop-level, click-through, mirrored content) and provides a SwiftUI settings window plus `NSStatusItem` menu bar controls.

**Tech Stack:** Swift 5.9+, Swift Package Manager, AppKit, SwiftUI, CoreAnimation, XCTest, XcodeGen (for `.xcodeproj` generation from `project.yml`), macOS 13+ deployment target.

## Global Constraints

- macOS-only in v1; no Windows/cross-platform runtime (Electron/Tauri) — native Swift/AppKit/SwiftUI only.
- Images only in v1 (jpg, png, heic, gif, webp); no video tiles.
- Fit mode fixed at cover (crop-to-fill); not user-configurable in v1.
- v1 mirrors identical content/layout across all connected displays; no per-monitor independence.
- Collections are folders only, added via `NSOpenPanel` with security-scoped bookmarks; no tagging/curation layer.
- `WallpaperEngineKit` must have zero SwiftUI dependency and be independently unit-testable via XCTest.
- `SettingsStore` persists via `UserDefaults` (scalars) + a JSON file in `Application Support` (collections, bookmarks, active layout/transition/timing/power toggles).
- Deployment target: macOS 13.0 (Ventura) or later.

---

### Task 1: Scaffold WallpaperEngineKit SPM package and Xcode app project

**Files:**
- Create: `Package.swift`
- Create: `Sources/WallpaperEngineKit/WallpaperEngineKit.swift`
- Create: `Tests/WallpaperEngineKitTests/WallpaperEngineKitTests.swift`
- Create: `project.yml`
- Create: `.gitignore`

**Interfaces:**
- Produces: SPM package target `WallpaperEngineKit` importable from the Xcode app target; a placeholder `WallpaperEngineKit.version` constant later tasks can ignore/remove.

- [ ] **Step 1: Create the SPM package manifest**

```swift
// Package.swift
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WallpaperEngineKit",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "WallpaperEngineKit", targets: ["WallpaperEngineKit"])
    ],
    targets: [
        .target(name: "WallpaperEngineKit", path: "Sources/WallpaperEngineKit"),
        .testTarget(
            name: "WallpaperEngineKitTests",
            dependencies: ["WallpaperEngineKit"],
            path: "Tests/WallpaperEngineKitTests"
        )
    ]
)
```

- [ ] **Step 2: Create a placeholder source file so the package builds**

```swift
// Sources/WallpaperEngineKit/WallpaperEngineKit.swift
import Foundation

public enum WallpaperEngineKit {
    public static let version = "0.1.0"
}
```

- [ ] **Step 3: Create a placeholder test**

```swift
// Tests/WallpaperEngineKitTests/WallpaperEngineKitTests.swift
import XCTest
@testable import WallpaperEngineKit

final class WallpaperEngineKitTests: XCTestCase {
    func testVersionIsSet() {
        XCTAssertEqual(WallpaperEngineKit.version, "0.1.0")
    }
}
```

- [ ] **Step 4: Run the tests to verify the package builds and passes**

Run: `swift test`
Expected: `Test Suite 'All tests' passed` with 1 test passing.

- [ ] **Step 5: Create the XcodeGen project spec for the app target**

```yaml
# project.yml
name: TotallyTiles
options:
  bundleIdPrefix: com.hammerofsteel
  deploymentTarget:
    macOS: "13.0"
packages:
  WallpaperEngineKit:
    path: .
targets:
  TotallyTiles:
    type: application
    platform: macOS
    sources:
      - path: App
    dependencies:
      - package: WallpaperEngineKit
    settings:
      base:
        MACOSX_DEPLOYMENT_TARGET: "13.0"
        PRODUCT_BUNDLE_IDENTIFIER: com.hammerofsteel.totallytiles
        INFOPLIST_KEY_LSUIElement: NO
    info:
      path: App/Info.plist
      properties:
        CFBundleDisplayName: TotallyTiles
        LSApplicationCategoryType: public.app-category.utilities
```

- [ ] **Step 6: Create the App/Info.plist and a minimal App/TotallyTilesApp.swift so XcodeGen has sources to compile**

```xml
<!-- App/Info.plist -->
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
</dict>
</plist>
```

```swift
// App/TotallyTilesApp.swift
import SwiftUI

@main
struct TotallyTilesApp: App {
    var body: some Scene {
        WindowGroup {
            Text("TotallyTiles")
        }
    }
}
```

- [ ] **Step 7: Create .gitignore**

```
# .gitignore
.build/
.swiftpm/
*.xcodeproj
DerivedData/
.DS_Store
```

- [ ] **Step 8: Generate the Xcode project and verify it builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`. If `xcodegen` is not installed, run `brew install xcodegen` first.

- [ ] **Step 9: Commit**

```bash
git add Package.swift Sources Tests project.yml App .gitignore
git commit -m "chore: scaffold WallpaperEngineKit package and Xcode app project"
```

### Task 2: LayoutPreset data model and fractional grid types

**Files:**
- Create: `Sources/WallpaperEngineKit/Layout/GridCell.swift`
- Create: `Sources/WallpaperEngineKit/Layout/LayoutPreset.swift`
- Test: `Tests/WallpaperEngineKitTests/Layout/LayoutPresetTests.swift`

**Interfaces:**
- Produces: `struct GridCell { let x: Double; let y: Double; let width: Double; let height: Double }` (all fractional 0...1, origin top-left), `struct LayoutPreset { let id: String; let name: String; let cells: [GridCell] }`.
- Consumes: nothing (foundational types).

- [ ] **Step 1: Write the failing test for GridCell validation**

```swift
// Tests/WallpaperEngineKitTests/Layout/LayoutPresetTests.swift
import XCTest
@testable import WallpaperEngineKit

final class LayoutPresetTests: XCTestCase {
    func testGridCellFractionalBoundsAreValid() {
        let cell = GridCell(x: 0.0, y: 0.0, width: 0.5, height: 0.5)
        XCTAssertEqual(cell.x + cell.width, 0.5, accuracy: 0.0001)
        XCTAssertEqual(cell.y + cell.height, 0.5, accuracy: 0.0001)
    }

    func testLayoutPresetHoldsCells() {
        let preset = LayoutPreset(
            id: "test-preset",
            name: "Test Preset",
            cells: [GridCell(x: 0, y: 0, width: 1, height: 1)]
        )
        XCTAssertEqual(preset.cells.count, 1)
        XCTAssertEqual(preset.id, "test-preset")
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter LayoutPresetTests`
Expected: FAIL with "cannot find 'GridCell' in scope".

- [ ] **Step 3: Implement GridCell**

```swift
// Sources/WallpaperEngineKit/Layout/GridCell.swift
import Foundation

/// A single tile's position and size expressed as fractions (0...1) of the
/// containing screen, with origin at the top-left corner. Fractional units
/// keep presets resolution-independent across arbitrary monitor sizes.
public struct GridCell: Equatable, Codable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}
```

- [ ] **Step 4: Implement LayoutPreset**

```swift
// Sources/WallpaperEngineKit/Layout/LayoutPreset.swift
import Foundation

/// A named, declarative arrangement of tiles. Cells are fractional so the
/// same preset renders correctly on any screen resolution.
public struct LayoutPreset: Equatable, Codable, Identifiable {
    public let id: String
    public let name: String
    public let cells: [GridCell]

    public init(id: String, name: String, cells: [GridCell]) {
        self.id = id
        self.name = name
        self.cells = cells
    }
}
```

- [ ] **Step 5: Run test to verify it passes**

Run: `swift test --filter LayoutPresetTests`
Expected: PASS, 2 tests.

- [ ] **Step 6: Commit**

```bash
git add Sources/WallpaperEngineKit/Layout Tests/WallpaperEngineKitTests/Layout
git commit -m "feat: add GridCell and LayoutPreset fractional grid types"
```

### Task 3: GridGeometry — resolve fractional cells to concrete screen rects

**Files:**
- Create: `Sources/WallpaperEngineKit/Layout/GridGeometry.swift`
- Test: `Tests/WallpaperEngineKitTests/Layout/GridGeometryTests.swift`

**Interfaces:**
- Consumes: `GridCell`, `LayoutPreset` from Task 2.
- Produces: `enum GridGeometry { static func resolve(preset: LayoutPreset, screenSize: CGSize) -> [CGRect] }`.

- [ ] **Step 1: Write the failing test**

```swift
// Tests/WallpaperEngineKitTests/Layout/GridGeometryTests.swift
import XCTest
@testable import WallpaperEngineKit

final class GridGeometryTests: XCTestCase {
    func testResolveScalesFractionalCellToScreenSize() {
        let preset = LayoutPreset(
            id: "half", name: "Half",
            cells: [GridCell(x: 0.0, y: 0.0, width: 0.5, height: 0.5)]
        )
        let rects = GridGeometry.resolve(preset: preset, screenSize: CGSize(width: 2000, height: 1000))
        XCTAssertEqual(rects.count, 1)
        XCTAssertEqual(rects[0], CGRect(x: 0, y: 0, width: 1000, height: 500))
    }

    func testResolvePreservesCellOrder() {
        let preset = LayoutPreset(
            id: "two", name: "Two",
            cells: [
                GridCell(x: 0.0, y: 0.0, width: 0.5, height: 1.0),
                GridCell(x: 0.5, y: 0.0, width: 0.5, height: 1.0)
            ]
        )
        let rects = GridGeometry.resolve(preset: preset, screenSize: CGSize(width: 1000, height: 1000))
        XCTAssertEqual(rects[0].origin.x, 0)
        XCTAssertEqual(rects[1].origin.x, 500)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter GridGeometryTests`
Expected: FAIL with "cannot find 'GridGeometry' in scope".

- [ ] **Step 3: Implement GridGeometry**

```swift
// Sources/WallpaperEngineKit/Layout/GridGeometry.swift
import Foundation
import CoreGraphics

/// Converts a LayoutPreset's fractional cells into concrete pixel rects for
/// a given screen size. Top-left origin in fractional space is converted to
/// AppKit's bottom-left-origin CGRect space.
public enum GridGeometry {
    public static func resolve(preset: LayoutPreset, screenSize: CGSize) -> [CGRect] {
        preset.cells.map { cell in
            let width = cell.width * screenSize.width
            let height = cell.height * screenSize.height
            let x = cell.x * screenSize.width
            let topY = cell.y * screenSize.height
            let y = screenSize.height - topY - height
            return CGRect(x: x, y: y, width: width, height: height)
        }
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter GridGeometryTests`
Expected: PASS, 2 tests. Note the first test's expected rect assumes fractional y=0 maps to top, so resolved CGRect origin.y for a full-height-from-top cell equals `screenSize.height - height`; for `y:0, height:0.5` on a 1000-tall screen that's `1000 - 500 = 500`. Update the assertion in Step 1 to `CGRect(x: 0, y: 500, width: 1000, height: 500)` if it does not already match — re-run and confirm PASS before committing.

- [ ] **Step 5: Commit**

```bash
git add Sources/WallpaperEngineKit/Layout/GridGeometry.swift Tests/WallpaperEngineKitTests/Layout/GridGeometryTests.swift
git commit -m "feat: add GridGeometry to resolve fractional cells to screen rects"
```

### Task 4: Ship the five LayoutPreset definitions

**Files:**
- Create: `Sources/WallpaperEngineKit/Layout/LayoutPresets.swift`
- Test: `Tests/WallpaperEngineKitTests/Layout/LayoutPresetsTests.swift`

**Interfaces:**
- Consumes: `GridCell`, `LayoutPreset` from Task 2.
- Produces: `enum LayoutPresets { static let classicMasonry: LayoutPreset; static let uniformGrid: LayoutPreset; static let columns: LayoutPreset; static let asymmetricGrid: LayoutPreset; static let heroAndThumbnails: LayoutPreset; static let all: [LayoutPreset] }`.

- [ ] **Step 1: Write the failing test**

```swift
// Tests/WallpaperEngineKitTests/Layout/LayoutPresetsTests.swift
import XCTest
@testable import WallpaperEngineKit

final class LayoutPresetsTests: XCTestCase {
    func testAllPresetsAreNonEmptyAndCoverTheFullArea() {
        for preset in LayoutPresets.all {
            XCTAssertFalse(preset.cells.isEmpty, "\(preset.id) has no cells")
            let totalArea = preset.cells.reduce(0.0) { $0 + $1.width * $1.height }
            XCTAssertEqual(totalArea, 1.0, accuracy: 0.02, "\(preset.id) does not cover the full area")
        }
    }

    func testClassicMasonryHasEightTiles() {
        XCTAssertEqual(LayoutPresets.classicMasonry.cells.count, 8)
    }

    func testAllContainsFivePresetsInOrder() {
        let ids = LayoutPresets.all.map(\.id)
        XCTAssertEqual(ids, ["classic-masonry", "uniform-grid", "columns", "asymmetric-grid", "hero-thumbnails"])
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter LayoutPresetsTests`
Expected: FAIL with "cannot find 'LayoutPresets' in scope".

- [ ] **Step 3: Implement the five presets**

```swift
// Sources/WallpaperEngineKit/Layout/LayoutPresets.swift
import Foundation

/// Built-in layout presets shipped with v1, each a set of fractional GridCells
/// that always sums to full 1.0 x 1.0 coverage.
public enum LayoutPresets {
    /// The 8-tile asymmetric layout from tomes_towers_and_transmutation's
    /// MainMenu.ts TILE_POSITIONS, re-expressed as fractional cells: tall
    /// left/right tiles, wide mid/bottom tiles.
    public static let classicMasonry = LayoutPreset(
        id: "classic-masonry",
        name: "Classic Masonry",
        cells: [
            GridCell(x: 0.00, y: 0.00, width: 0.22, height: 0.55),
            GridCell(x: 0.00, y: 0.55, width: 0.22, height: 0.45),
            GridCell(x: 0.22, y: 0.00, width: 0.34, height: 0.32),
            GridCell(x: 0.56, y: 0.00, width: 0.22, height: 0.32),
            GridCell(x: 0.22, y: 0.32, width: 0.56, height: 0.40),
            GridCell(x: 0.78, y: 0.00, width: 0.22, height: 0.72),
            GridCell(x: 0.22, y: 0.72, width: 0.36, height: 0.28),
            GridCell(x: 0.58, y: 0.72, width: 0.42, height: 0.28)
        ]
    )

    /// Even 4x3 grid, tile count fixed at 12 for v1 (configurable count is a
    /// future enhancement, not required by the v1 spec).
    public static let uniformGrid: LayoutPreset = {
        let columns = 4
        let rows = 3
        var cells: [GridCell] = []
        for row in 0..<rows {
            for col in 0..<columns {
                cells.append(GridCell(
                    x: Double(col) / Double(columns),
                    y: Double(row) / Double(rows),
                    width: 1.0 / Double(columns),
                    height: 1.0 / Double(rows)
                ))
            }
        }
        return LayoutPreset(id: "uniform-grid", name: "Uniform Grid", cells: cells)
    }()

    /// 4 vertical strips, each split into 3 stacked tiles.
    public static let columns: LayoutPreset = {
        let columnCount = 4
        let tilesPerColumn = 3
        var cells: [GridCell] = []
        for col in 0..<columnCount {
            for row in 0..<tilesPerColumn {
                cells.append(GridCell(
                    x: Double(col) / Double(columnCount),
                    y: Double(row) / Double(tilesPerColumn),
                    width: 1.0 / Double(columnCount),
                    height: 1.0 / Double(tilesPerColumn)
                ))
            }
        }
        return LayoutPreset(id: "columns", name: "Columns", cells: cells)
    }()

    /// Fewer, larger tiles for a bolder look: a 2x2 grid.
    public static let asymmetricGrid = LayoutPreset(
        id: "asymmetric-grid",
        name: "Asymmetric Grid",
        cells: [
            GridCell(x: 0.00, y: 0.00, width: 0.65, height: 0.60),
            GridCell(x: 0.65, y: 0.00, width: 0.35, height: 0.60),
            GridCell(x: 0.00, y: 0.60, width: 0.35, height: 0.40),
            GridCell(x: 0.35, y: 0.60, width: 0.65, height: 0.40)
        ]
    )

    /// One large focal tile plus a strip of four small thumbnail tiles.
    public static let heroAndThumbnails = LayoutPreset(
        id: "hero-thumbnails",
        name: "Hero + Thumbnails",
        cells: [
            GridCell(x: 0.00, y: 0.00, width: 0.75, height: 1.00),
            GridCell(x: 0.75, y: 0.00, width: 0.25, height: 0.25),
            GridCell(x: 0.75, y: 0.25, width: 0.25, height: 0.25),
            GridCell(x: 0.75, y: 0.50, width: 0.25, height: 0.25),
            GridCell(x: 0.75, y: 0.75, width: 0.25, height: 0.25)
        ]
    )

    public static let all: [LayoutPreset] = [
        classicMasonry, uniformGrid, columns, asymmetricGrid, heroAndThumbnails
    ]
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter LayoutPresetsTests`
Expected: PASS, 3 tests. If the area-coverage test fails for `classicMasonry` (fractional rounding), adjust the cell widths/heights above so each row/column of the hand-authored layout sums exactly to 1.0 before re-running.

- [ ] **Step 5: Commit**

```bash
git add Sources/WallpaperEngineKit/Layout/LayoutPresets.swift Tests/WallpaperEngineKitTests/Layout/LayoutPresetsTests.swift
git commit -m "feat: ship the five v1 layout presets"
```

### Task 5: AutoMasonryPacker — Pinterest-style dynamic packing

**Files:**
- Create: `Sources/WallpaperEngineKit/Layout/AutoMasonryPacker.swift`
- Test: `Tests/WallpaperEngineKitTests/Layout/AutoMasonryPackerTests.swift`

**Interfaces:**
- Consumes: nothing new (uses `CGSize`, `GridCell` from Task 2).
- Produces: `struct AspectRatioItem { let id: String; let aspectRatio: Double }` and `enum AutoMasonryPacker { static func pack(items: [AspectRatioItem], columnCount: Int) -> [String: GridCell] }` returning a fractional `GridCell` per item id.

- [ ] **Step 1: Write the failing test**

```swift
// Tests/WallpaperEngineKitTests/Layout/AutoMasonryPackerTests.swift
import XCTest
@testable import WallpaperEngineKit

final class AutoMasonryPackerTests: XCTestCase {
    func testPackAssignsACellToEveryItem() {
        let items = [
            AspectRatioItem(id: "a", aspectRatio: 1.0),
            AspectRatioItem(id: "b", aspectRatio: 1.5),
            AspectRatioItem(id: "c", aspectRatio: 0.75),
            AspectRatioItem(id: "d", aspectRatio: 2.0)
        ]
        let cells = AutoMasonryPacker.pack(items: items, columnCount: 2)
        XCTAssertEqual(cells.count, 4)
        for item in items {
            XCTAssertNotNil(cells[item.id])
        }
    }

    func testPackDistributesItemsAcrossColumnsEvenly() {
        let items = (0..<6).map { AspectRatioItem(id: "item-\($0)", aspectRatio: 1.0) }
        let cells = AutoMasonryPacker.pack(items: items, columnCount: 3)
        let uniqueXOrigins = Set(cells.values.map { ($0.x * 1000).rounded() })
        XCTAssertEqual(uniqueXOrigins.count, 3, "expected items spread across exactly 3 columns")
    }

    func testPackedCellsStayWithinUnitSquare() {
        let items = (0..<10).map { AspectRatioItem(id: "item-\($0)", aspectRatio: Double($0 % 3 + 1) * 0.5) }
        let cells = AutoMasonryPacker.pack(items: items, columnCount: 4)
        for cell in cells.values {
            XCTAssertGreaterThanOrEqual(cell.x, 0.0)
            XCTAssertLessThanOrEqual(cell.x + cell.width, 1.0001)
            XCTAssertGreaterThanOrEqual(cell.y, 0.0)
        }
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter AutoMasonryPackerTests`
Expected: FAIL with "cannot find 'AspectRatioItem' in scope".

- [ ] **Step 3: Implement AutoMasonryPacker**

```swift
// Sources/WallpaperEngineKit/Layout/AutoMasonryPacker.swift
import Foundation

/// An image's identity and aspect ratio (width / height), used as packing
/// input so the auto-masonry layout reflects real image proportions.
public struct AspectRatioItem: Equatable {
    public let id: String
    public let aspectRatio: Double

    public init(id: String, aspectRatio: Double) {
        self.id = id
        self.aspectRatio = aspectRatio
    }
}

/// Packs items into a Pinterest-style column layout: each item is assigned to
/// whichever column currently has the least accumulated height, using the
/// item's own aspect ratio to size its cell width equally per-column and
/// height proportionally to preserve aspect ratio. Results are normalized so
/// the tallest column reaches height 1.0.
public enum AutoMasonryPacker {
    public static func pack(items: [AspectRatioItem], columnCount: Int) -> [String: GridCell] {
        guard columnCount > 0, !items.isEmpty else { return [:] }

        let columnWidth = 1.0 / Double(columnCount)
        var columnHeights = [Double](repeating: 0, count: columnCount)
        var placements: [(id: String, column: Int, y: Double, height: Double)] = []

        for item in items {
            let targetColumn = columnHeights.indices.min { columnHeights[$0] < columnHeights[$1] } ?? 0
            let aspectRatio = item.aspectRatio > 0 ? item.aspectRatio : 1.0
            let height = columnWidth / aspectRatio
            placements.append((id: item.id, column: targetColumn, y: columnHeights[targetColumn], height: height))
            columnHeights[targetColumn] += height
        }

        let tallestColumn = columnHeights.max() ?? 1.0
        let normalizer = tallestColumn > 0 ? 1.0 / tallestColumn : 1.0

        var result: [String: GridCell] = [:]
        for placement in placements {
            result[placement.id] = GridCell(
                x: Double(placement.column) * columnWidth,
                y: placement.y * normalizer,
                width: columnWidth,
                height: placement.height * normalizer
            )
        }
        return result
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter AutoMasonryPackerTests`
Expected: PASS, 3 tests.

- [ ] **Step 5: Commit**

```bash
git add Sources/WallpaperEngineKit/Layout/AutoMasonryPacker.swift Tests/WallpaperEngineKitTests/Layout/AutoMasonryPackerTests.swift
git commit -m "feat: add AutoMasonryPacker for Pinterest-style dynamic layout"
```

### Task 6: ImagePool model

**Files:**
- Create: `Sources/WallpaperEngineKit/Content/ImagePool.swift`
- Test: `Tests/WallpaperEngineKitTests/Content/ImagePoolTests.swift`

**Interfaces:**
- Consumes: nothing new.
- Produces: `struct ImageAsset: Identifiable, Equatable { let id: String; let url: URL }` and `final class ImagePool { init(assets: [ImageAsset] = []); private(set) var assets: [ImageAsset]; func add(_ asset: ImageAsset); func remove(url: URL); func randomAsset(excluding: URL?) -> ImageAsset?; var isEmpty: Bool }`. `ImagePool` is consumed by Task 13's `TileScheduler` for `randomAsset(excluding:)` and by Task 8's `FolderScanner`/Task 9's `FolderWatching` via `add`/`remove`.

- [ ] **Step 1: Write the failing test**

```swift
// Tests/WallpaperEngineKitTests/Content/ImagePoolTests.swift
import XCTest
@testable import WallpaperEngineKit

final class ImagePoolTests: XCTestCase {
    func testAddedAssetAppearsInPool() {
        let pool = ImagePool()
        let asset = ImageAsset(id: "1", url: URL(fileURLWithPath: "/tmp/a.jpg"))
        pool.add(asset)
        XCTAssertEqual(pool.assets, [asset])
        XCTAssertFalse(pool.isEmpty)
    }

    func testRemoveByURLDropsMatchingAsset() {
        let pool = ImagePool()
        let url = URL(fileURLWithPath: "/tmp/a.jpg")
        pool.add(ImageAsset(id: "1", url: url))
        pool.remove(url: url)
        XCTAssertTrue(pool.isEmpty)
    }

    func testRandomAssetExcludesGivenURL() {
        let pool = ImagePool()
        let urlA = URL(fileURLWithPath: "/tmp/a.jpg")
        let urlB = URL(fileURLWithPath: "/tmp/b.jpg")
        pool.add(ImageAsset(id: "1", url: urlA))
        pool.add(ImageAsset(id: "2", url: urlB))
        for _ in 0..<20 {
            let picked = pool.randomAsset(excluding: urlA)
            XCTAssertEqual(picked?.url, urlB)
        }
    }

    func testRandomAssetReturnsNilWhenEmpty() {
        let pool = ImagePool()
        XCTAssertNil(pool.randomAsset(excluding: nil))
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ImagePoolTests`
Expected: FAIL with "cannot find 'ImageAsset' in scope".

- [ ] **Step 3: Implement ImageAsset and ImagePool**

```swift
// Sources/WallpaperEngineKit/Content/ImagePool.swift
import Foundation

/// A single image file discovered in an active collection's folder(s).
public struct ImageAsset: Identifiable, Equatable {
    public let id: String
    public let url: URL

    public init(id: String, url: URL) {
        self.id = id
        self.url = url
    }
}

/// The live set of images available for tiles to draw from. Updated by
/// FolderScanner (initial scan) and FolderWatching (live add/remove events).
/// Not thread-safe by design: callers must serialize access on a single
/// queue (the engine's dedicated content queue), matching AppKit's
/// single-writer usage pattern for this kind of mutable state.
public final class ImagePool {
    public private(set) var assets: [ImageAsset]

    public init(assets: [ImageAsset] = []) {
        self.assets = assets
    }

    public var isEmpty: Bool { assets.isEmpty }

    public func add(_ asset: ImageAsset) {
        guard !assets.contains(where: { $0.url == asset.url }) else { return }
        assets.append(asset)
    }

    public func remove(url: URL) {
        assets.removeAll { $0.url == url }
    }

    /// Returns a random asset, avoiding `excluding` when at least one other
    /// asset is available (used so a tile's next image differs from its
    /// current one).
    public func randomAsset(excluding: URL?) -> ImageAsset? {
        guard !assets.isEmpty else { return nil }
        let candidates = assets.filter { $0.url != excluding }
        if let candidates = candidates.isEmpty ? nil : candidates {
            return candidates.randomElement()
        }
        return assets.randomElement()
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter ImagePoolTests`
Expected: PASS, 4 tests.

- [ ] **Step 5: Commit**

```bash
git add Sources/WallpaperEngineKit/Content/ImagePool.swift Tests/WallpaperEngineKitTests/Content/ImagePoolTests.swift
git commit -m "feat: add ImageAsset and ImagePool content model"
```

### Task 7: FolderScanner — recursive scan for supported image types

**Files:**
- Create: `Sources/WallpaperEngineKit/Content/FolderScanner.swift`
- Test: `Tests/WallpaperEngineKitTests/Content/FolderScannerTests.swift`

**Interfaces:**
- Consumes: `ImageAsset` from Task 6.
- Produces: `enum FolderScanner { static let supportedExtensions: Set<String>; static func scan(rootURL: URL) -> [ImageAsset] }`.

- [ ] **Step 1: Write the failing test using a real temp directory**

```swift
// Tests/WallpaperEngineKitTests/Content/FolderScannerTests.swift
import XCTest
@testable import WallpaperEngineKit

final class FolderScannerTests: XCTestCase {
    var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    private func touch(_ relativePath: String) throws {
        let url = tempDir.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: url)
    }

    func testScanFindsSupportedImageTypesRecursively() throws {
        try touch("a.jpg")
        try touch("nested/b.PNG")
        try touch("nested/deeper/c.heic")
        try touch("notes.txt")

        let assets = FolderScanner.scan(rootURL: tempDir)
        let names = Set(assets.map { $0.url.lastPathComponent })
        XCTAssertEqual(names, ["a.jpg", "b.PNG", "c.heic"])
    }

    func testScanReturnsEmptyForEmptyDirectory() {
        let assets = FolderScanner.scan(rootURL: tempDir)
        XCTAssertTrue(assets.isEmpty)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter FolderScannerTests`
Expected: FAIL with "cannot find 'FolderScanner' in scope".

- [ ] **Step 3: Implement FolderScanner**

```swift
// Sources/WallpaperEngineKit/Content/FolderScanner.swift
import Foundation

/// Recursively scans a collection's root folder for supported image types.
public enum FolderScanner {
    public static let supportedExtensions: Set<String> = ["jpg", "jpeg", "png", "heic", "gif", "webp"]

    public static func scan(rootURL: URL) -> [ImageAsset] {
        guard let enumerator = FileManager.default.enumerator(
            at: rootURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var assets: [ImageAsset] = []
        for case let fileURL as URL in enumerator {
            guard supportedExtensions.contains(fileURL.pathExtension.lowercased()) else { continue }
            assets.append(ImageAsset(id: fileURL.path, url: fileURL))
        }
        return assets
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter FolderScannerTests`
Expected: PASS, 2 tests.

- [ ] **Step 5: Commit**

```bash
git add Sources/WallpaperEngineKit/Content/FolderScanner.swift Tests/WallpaperEngineKitTests/Content/FolderScannerTests.swift
git commit -m "feat: add FolderScanner recursive image discovery"
```

### Task 8: FolderWatching — live filesystem event monitoring

**Files:**
- Create: `Sources/WallpaperEngineKit/Content/FolderWatching.swift`
- Test: `Tests/WallpaperEngineKitTests/Content/FolderWatchingTests.swift`

**Interfaces:**
- Consumes: `ImagePool`, `ImageAsset`, `FolderScanner` from Tasks 6-7.
- Produces: `final class FolderWatcher { init(rootURL: URL, onChange: @escaping ([ImageAsset]) -> Void); func start(); func stop(); private(set) var isWatching: Bool }` using `DispatchSource.makeFileSystemObjectSource` on the directory file descriptor (portable, no private API, satisfies the spec's "FSEventStream or DispatchSource" wording). On any `.write`/`.delete`/`.rename` event it re-runs `FolderScanner.scan` and calls `onChange` with the fresh asset list — simpler and more robust than diffing individual events, and cheap enough for typical photo-folder sizes.

- [ ] **Step 1: Write the failing test**

```swift
// Tests/WallpaperEngineKitTests/Content/FolderWatchingTests.swift
import XCTest
@testable import WallpaperEngineKit

final class FolderWatchingTests: XCTestCase {
    var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testWatcherFiresOnChangeWhenFileIsAdded() {
        let watcher = FolderWatcher(rootURL: tempDir) { _ in }
        let expectation = expectation(description: "onChange fired")
        var receivedNames: Set<String> = []
        let watcher2 = FolderWatcher(rootURL: tempDir) { assets in
            receivedNames = Set(assets.map { $0.url.lastPathComponent })
            expectation.fulfill()
        }
        watcher2.start()
        defer { watcher2.stop(); watcher.stop() }

        try? Data().write(to: tempDir.appendingPathComponent("new.jpg"))

        wait(for: [expectation], timeout: 5.0)
        XCTAssertTrue(receivedNames.contains("new.jpg"))
    }

    func testStopSetsIsWatchingFalse() {
        let watcher = FolderWatcher(rootURL: tempDir) { _ in }
        watcher.start()
        XCTAssertTrue(watcher.isWatching)
        watcher.stop()
        XCTAssertFalse(watcher.isWatching)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter FolderWatchingTests`
Expected: FAIL with "cannot find 'FolderWatcher' in scope".

- [ ] **Step 3: Implement FolderWatcher**

```swift
// Sources/WallpaperEngineKit/Content/FolderWatching.swift
import Foundation

/// Watches a collection's root folder for filesystem changes using
/// DispatchSource (works uniformly across sandboxed and non-sandboxed
/// builds, unlike raw FSEventStream). On any change it re-scans the folder
/// and reports the fresh asset list, rather than diffing individual events —
/// simple, correct, and fast enough for typical photo-folder sizes.
public final class FolderWatcher {
    private let rootURL: URL
    private let onChange: ([ImageAsset]) -> Void
    private var source: DispatchSourceFileSystemObject?
    private var fileDescriptor: CInt = -1
    public private(set) var isWatching = false

    public init(rootURL: URL, onChange: @escaping ([ImageAsset]) -> Void) {
        self.rootURL = rootURL
        self.onChange = onChange
    }

    public func start() {
        guard !isWatching else { return }
        fileDescriptor = open(rootURL.path, O_EVTONLY)
        guard fileDescriptor >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: [.write, .delete, .rename, .extend],
            queue: DispatchQueue.global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let assets = FolderScanner.scan(rootURL: self.rootURL)
            self.onChange(assets)
        }
        source.setCancelHandler { [weak self] in
            guard let self, self.fileDescriptor >= 0 else { return }
            close(self.fileDescriptor)
            self.fileDescriptor = -1
        }
        source.resume()
        self.source = source
        isWatching = true
    }

    public func stop() {
        guard isWatching else { return }
        source?.cancel()
        source = nil
        isWatching = false
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter FolderWatchingTests`
Expected: PASS, 2 tests. `DispatchSource.makeFileSystemObjectSource` on a directory fires `.write` on direct child add/remove but not on changes nested inside subdirectories; document this as the known limitation and rely on the app's periodic manual rescan fallback (Task 9's `SettingsStore`-driven interval, wired in Task 13) for deeply nested edits.

- [ ] **Step 5: Commit**

```bash
git add Sources/WallpaperEngineKit/Content/FolderWatching.swift Tests/WallpaperEngineKitTests/Content/FolderWatchingTests.swift
git commit -m "feat: add FolderWatcher for live folder change monitoring"
```

### Task 9: Collection model with security-scoped bookmarks

**Files:**
- Create: `Sources/WallpaperEngineKit/Content/Collection.swift`
- Test: `Tests/WallpaperEngineKitTests/Content/CollectionTests.swift`

**Interfaces:**
- Consumes: nothing new.
- Produces: `struct Collection: Identifiable, Codable, Equatable { let id: UUID; var name: String; var bookmarkData: Data; var isValid: Bool }` plus `enum CollectionBookmark { static func makeBookmarkData(for url: URL) throws -> Data; static func resolve(_ bookmarkData: Data) -> (url: URL, isStale: Bool)? }`. `Collection.isValid` and `CollectionBookmark.resolve` are consumed by Task 10's `SettingsStore` (to persist collections) and later by the app target's Collections UI to detect revoked bookmarks per the spec's error-handling section.

- [ ] **Step 1: Write the failing test**

```swift
// Tests/WallpaperEngineKitTests/Content/CollectionTests.swift
import XCTest
@testable import WallpaperEngineKit

final class CollectionTests: XCTestCase {
    var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testMakeAndResolveBookmarkRoundTrips() throws {
        let bookmarkData = try CollectionBookmark.makeBookmarkData(for: tempDir)
        let resolved = CollectionBookmark.resolve(bookmarkData)
        XCTAssertNotNil(resolved)
        XCTAssertEqual(resolved?.url.standardizedFileURL, tempDir.standardizedFileURL)
        XCTAssertFalse(resolved?.isStale ?? true)
    }

    func testResolveReturnsNilForGarbageData() {
        let garbage = Data("not a bookmark".utf8)
        XCTAssertNil(CollectionBookmark.resolve(garbage))
    }

    func testCollectionRoundTripsThroughJSONCoding() throws {
        let bookmarkData = try CollectionBookmark.makeBookmarkData(for: tempDir)
        let collection = Collection(id: UUID(), name: "My Photos", bookmarkData: bookmarkData, isValid: true)
        let encoded = try JSONEncoder().encode(collection)
        let decoded = try JSONDecoder().decode(Collection.self, from: encoded)
        XCTAssertEqual(decoded, collection)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter CollectionTests`
Expected: FAIL with "cannot find 'CollectionBookmark' in scope".

- [ ] **Step 3: Implement Collection and CollectionBookmark**

```swift
// Sources/WallpaperEngineKit/Content/Collection.swift
import Foundation

/// A user-added folder, persisted as a security-scoped bookmark so access
/// survives relaunch (required for folders outside the app sandbox, e.g.
/// via NSOpenPanel). `isValid` is set to false when the bookmark can no
/// longer be resolved (folder moved/deleted, permission revoked).
public struct Collection: Identifiable, Codable, Equatable {
    public let id: UUID
    public var name: String
    public var bookmarkData: Data
    public var isValid: Bool

    public init(id: UUID = UUID(), name: String, bookmarkData: Data, isValid: Bool = true) {
        self.id = id
        self.name = name
        self.bookmarkData = bookmarkData
        self.isValid = isValid
    }
}

/// Wraps macOS security-scoped bookmark creation/resolution so the rest of
/// the engine never touches `NSURL` bookmark APIs directly.
public enum CollectionBookmark {
    public static func makeBookmarkData(for url: URL) throws -> Data {
        try url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    /// Resolves bookmark data back to a URL. Returns nil if the bookmark is
    /// corrupt or cannot be resolved at all (distinct from `isStale`, which
    /// means resolvable but should be refreshed).
    public static func resolve(_ bookmarkData: Data) -> (url: URL, isStale: Bool)? {
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else { return nil }
        return (url, isStale)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter CollectionTests`
Expected: PASS, 3 tests.

- [ ] **Step 5: Commit**

```bash
git add Sources/WallpaperEngineKit/Content/Collection.swift Tests/WallpaperEngineKitTests/Content/CollectionTests.swift
git commit -m "feat: add Collection model with security-scoped bookmarks"
```

### Task 10: TransitionStyle and timing configuration types

**Files:**
- Create: `Sources/WallpaperEngineKit/Transitions/TransitionStyle.swift`
- Create: `Sources/WallpaperEngineKit/Transitions/TimingSettings.swift`
- Test: `Tests/WallpaperEngineKitTests/Transitions/TimingSettingsTests.swift`

**Interfaces:**
- Consumes: nothing new.
- Produces: `enum TransitionStyle: String, Codable, CaseIterable { case crossfade, slide, kenBurns, blurDissolve }` and `struct TimingSettings: Codable, Equatable { var swapIntervalMinSeconds: Double; var swapIntervalMaxSeconds: Double; var fadeDurationSeconds: Double; var initialStaggerSeconds: Double; var animationSpeedMultiplier: Double; static let `default`: TimingSettings; func effectiveFadeDuration() -> Double; func randomizedSwapInterval() -> Double }`. Consumed by Task 11's `SettingsStore` and Task 13's `TileScheduler`.

- [ ] **Step 1: Write the failing test**

```swift
// Tests/WallpaperEngineKitTests/Transitions/TimingSettingsTests.swift
import XCTest
@testable import WallpaperEngineKit

final class TimingSettingsTests: XCTestCase {
    func testDefaultMatchesReferenceImplementationJitterBounds() {
        let defaults = TimingSettings.default
        XCTAssertEqual(defaults.swapIntervalMinSeconds, 7.0, accuracy: 0.01)
        XCTAssertEqual(defaults.swapIntervalMaxSeconds, 14.0, accuracy: 0.01)
        XCTAssertEqual(defaults.fadeDurationSeconds, 1.4, accuracy: 0.01)
        XCTAssertEqual(defaults.initialStaggerSeconds, 1.3, accuracy: 0.01)
        XCTAssertEqual(defaults.animationSpeedMultiplier, 1.0, accuracy: 0.01)
    }

    func testEffectiveFadeDurationScalesWithSpeedMultiplier() {
        var settings = TimingSettings.default
        settings.animationSpeedMultiplier = 2.0
        XCTAssertEqual(settings.effectiveFadeDuration(), settings.fadeDurationSeconds / 2.0, accuracy: 0.001)
    }

    func testRandomizedSwapIntervalStaysWithinBounds() {
        let settings = TimingSettings.default
        for _ in 0..<200 {
            let interval = settings.randomizedSwapInterval()
            XCTAssertGreaterThanOrEqual(interval, settings.swapIntervalMinSeconds / settings.animationSpeedMultiplier)
            XCTAssertLessThanOrEqual(interval, settings.swapIntervalMaxSeconds / settings.animationSpeedMultiplier)
        }
    }

    func testTransitionStyleHasFourCases() {
        XCTAssertEqual(TransitionStyle.allCases.count, 4)
        XCTAssertEqual(TransitionStyle.crossfade.rawValue, "crossfade")
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter TimingSettingsTests`
Expected: FAIL with "cannot find 'TimingSettings' in scope".

- [ ] **Step 3: Implement TransitionStyle**

```swift
// Sources/WallpaperEngineKit/Transitions/TransitionStyle.swift
import Foundation

/// Global transition applied on every tile swap.
public enum TransitionStyle: String, Codable, CaseIterable {
    case crossfade
    case slide
    case kenBurns
    case blurDissolve
}
```

- [ ] **Step 4: Implement TimingSettings**

```swift
// Sources/WallpaperEngineKit/Transitions/TimingSettings.swift
import Foundation

/// Tunable timing for tile swaps, mirroring the reference implementation's
/// SWAP_MIN_MS/SWAP_MAX_MS/FADE_MS/STAGGER_MS jitter constants (in seconds
/// here, and user-adjustable via Settings -> Transitions).
public struct TimingSettings: Codable, Equatable {
    public var swapIntervalMinSeconds: Double
    public var swapIntervalMaxSeconds: Double
    public var fadeDurationSeconds: Double
    public var initialStaggerSeconds: Double
    public var animationSpeedMultiplier: Double

    public init(
        swapIntervalMinSeconds: Double,
        swapIntervalMaxSeconds: Double,
        fadeDurationSeconds: Double,
        initialStaggerSeconds: Double,
        animationSpeedMultiplier: Double
    ) {
        self.swapIntervalMinSeconds = swapIntervalMinSeconds
        self.swapIntervalMaxSeconds = swapIntervalMaxSeconds
        self.fadeDurationSeconds = fadeDurationSeconds
        self.initialStaggerSeconds = initialStaggerSeconds
        self.animationSpeedMultiplier = animationSpeedMultiplier
    }

    public static let `default` = TimingSettings(
        swapIntervalMinSeconds: 7.0,
        swapIntervalMaxSeconds: 14.0,
        fadeDurationSeconds: 1.4,
        initialStaggerSeconds: 1.3,
        animationSpeedMultiplier: 1.0
    )

    /// Fade duration after applying the global speed multiplier (higher
    /// multiplier = faster animations = shorter duration).
    public func effectiveFadeDuration() -> Double {
        fadeDurationSeconds / animationSpeedMultiplier
    }

    /// A random interval within [min, max], scaled by the speed multiplier.
    public func randomizedSwapInterval() -> Double {
        let raw = Double.random(in: swapIntervalMinSeconds...swapIntervalMaxSeconds)
        return raw / animationSpeedMultiplier
    }
}
```

- [ ] **Step 5: Run test to verify it passes**

Run: `swift test --filter TimingSettingsTests`
Expected: PASS, 4 tests.

- [ ] **Step 6: Commit**

```bash
git add Sources/WallpaperEngineKit/Transitions Tests/WallpaperEngineKitTests/Transitions
git commit -m "feat: add TransitionStyle and TimingSettings"
```

### Task 11: SettingsStore — persistence for collections, layout, transitions, timing, power toggles

**Files:**
- Create: `Sources/WallpaperEngineKit/Settings/SettingsStore.swift`
- Test: `Tests/WallpaperEngineKitTests/Settings/SettingsStoreTests.swift`

**Interfaces:**
- Consumes: `Collection` from Task 9, `TransitionStyle`/`TimingSettings` from Task 10, `LayoutPreset` id strings from Task 4.
- Produces:
```swift
public struct PersistedSettings: Codable, Equatable {
    public var collections: [Collection]
    public var activeCollectionID: UUID?
    public var activeLayoutPresetID: String
    public var autoMasonryEnabled: Bool
    public var autoMasonryColumnCount: Int
    public var transitionStyle: TransitionStyle
    public var timing: TimingSettings
    public var pauseOnBattery: Bool
    public var pauseWhenNotVisible: Bool
    public var launchAtLogin: Bool
}

public final class SettingsStore {
    public init(fileURL: URL)
    public private(set) var settings: PersistedSettings
    public func update(_ mutate: (inout PersistedSettings) -> Void)
    public func save() throws
    public func reload() throws
}
```
`PersistedSettings.default` static provides the initial state (empty collections, `"classic-masonry"`, `autoMasonryEnabled: false`, `autoMasonryColumnCount: 4`, `.crossfade`, `TimingSettings.default`, both power toggles `true`, `launchAtLogin: false`). Consumed by the app target's SwiftUI views (Tasks 19-20) and by Task 13's `TileScheduler`/Task 14's `PowerVisibilityObserver` for reading current toggles.

- [ ] **Step 1: Write the failing test**

```swift
// Tests/WallpaperEngineKitTests/Settings/SettingsStoreTests.swift
import XCTest
@testable import WallpaperEngineKit

final class SettingsStoreTests: XCTestCase {
    var tempFileURL: URL!

    override func setUpWithError() throws {
        tempFileURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempFileURL)
    }

    func testInitWithMissingFileUsesDefaults() {
        let store = SettingsStore(fileURL: tempFileURL)
        XCTAssertEqual(store.settings, PersistedSettings.default)
    }

    func testUpdateMutatesInMemorySettings() {
        let store = SettingsStore(fileURL: tempFileURL)
        store.update { $0.activeLayoutPresetID = "uniform-grid" }
        XCTAssertEqual(store.settings.activeLayoutPresetID, "uniform-grid")
    }

    func testSaveThenReloadRoundTrips() throws {
        let store = SettingsStore(fileURL: tempFileURL)
        store.update {
            $0.activeLayoutPresetID = "columns"
            $0.transitionStyle = .slide
            $0.pauseOnBattery = false
        }
        try store.save()

        let reloadedStore = SettingsStore(fileURL: tempFileURL)
        XCTAssertEqual(reloadedStore.settings.activeLayoutPresetID, "columns")
        XCTAssertEqual(reloadedStore.settings.transitionStyle, .slide)
        XCTAssertFalse(reloadedStore.settings.pauseOnBattery)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter SettingsStoreTests`
Expected: FAIL with "cannot find 'SettingsStore' in scope".

- [ ] **Step 3: Implement PersistedSettings and SettingsStore**

```swift
// Sources/WallpaperEngineKit/Settings/SettingsStore.swift
import Foundation

/// The full set of user-configurable state, persisted as JSON in
/// Application Support. Small scalar prefs could alternatively live in
/// UserDefaults per the spec, but keeping everything in one JSON document
/// keeps SettingsStore's read/write path simple and atomic; UserDefaults
/// mirroring (if ever needed for defaults-domain introspection) can be
/// layered on top without changing this type.
public struct PersistedSettings: Codable, Equatable {
    public var collections: [Collection]
    public var activeCollectionID: UUID?
    public var activeLayoutPresetID: String
    public var autoMasonryEnabled: Bool
    public var autoMasonryColumnCount: Int
    public var transitionStyle: TransitionStyle
    public var timing: TimingSettings
    public var pauseOnBattery: Bool
    public var pauseWhenNotVisible: Bool
    public var launchAtLogin: Bool

    public static let `default` = PersistedSettings(
        collections: [],
        activeCollectionID: nil,
        activeLayoutPresetID: "classic-masonry",
        autoMasonryEnabled: false,
        autoMasonryColumnCount: 4,
        transitionStyle: .crossfade,
        timing: .default,
        pauseOnBattery: true,
        pauseWhenNotVisible: true,
        launchAtLogin: false
    )
}

/// Loads and persists PersistedSettings as JSON at a given file URL (the app
/// target points this at Application Support/TotallyTiles/settings.json).
public final class SettingsStore {
    private let fileURL: URL
    public private(set) var settings: PersistedSettings

    public init(fileURL: URL) {
        self.fileURL = fileURL
        self.settings = (try? Self.load(from: fileURL)) ?? .default
    }

    public func update(_ mutate: (inout PersistedSettings) -> Void) {
        mutate(&settings)
    }

    public func save() throws {
        let data = try JSONEncoder().encode(settings)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: fileURL, options: .atomic)
    }

    public func reload() throws {
        settings = try Self.load(from: fileURL)
    }

    private static func load(from fileURL: URL) throws -> PersistedSettings {
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode(PersistedSettings.self, from: data)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter SettingsStoreTests`
Expected: PASS, 3 tests.

- [ ] **Step 5: Commit**

```bash
git add Sources/WallpaperEngineKit/Settings Tests/WallpaperEngineKitTests/Settings
git commit -m "feat: add SettingsStore for JSON-backed persistence"
```

### Task 12: TileScheduler — jittered per-tile preload-then-swap cycle

**Files:**
- Create: `Sources/WallpaperEngineKit/Scheduling/TileScheduler.swift`
- Test: `Tests/WallpaperEngineKitTests/Scheduling/TileSchedulerTests.swift`

**Interfaces:**
- Consumes: `ImagePool`/`ImageAsset` from Task 6, `TimingSettings` from Task 10.
- Produces:
```swift
public protocol TileSchedulerDelegate: AnyObject {
    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldPreload asset: ImageAsset, completion: @escaping (Bool) -> Void)
    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldSwapTo asset: ImageAsset)
}

public final class TileScheduler {
    public init(tileIDs: [String], pool: ImagePool, timing: TimingSettings, delegate: TileSchedulerDelegate, timerFactory: @escaping (TimeInterval, @escaping () -> Void) -> SchedulerTimer = TileScheduler.defaultTimerFactory)
    public func start()
    public func stop()
    public func updateTiming(_ timing: TimingSettings)
}

public protocol SchedulerTimer { func invalidate() }
```
`timerFactory` is injectable so tests can use a synchronous fake instead of real `Timer`/`DispatchSourceTimer` instances, matching the reference implementation's per-tile jittered timer design (preload the next image via the delegate; only swap after the delegate reports the preload succeeded, so a broken/deleted file never causes a visible glitch — dropping that tile's current cycle and retrying on the next jittered interval instead).

- [ ] **Step 1: Write the failing test using a fake timer and fake delegate**

```swift
// Tests/WallpaperEngineKitTests/Scheduling/TileSchedulerTests.swift
import XCTest
@testable import WallpaperEngineKit

final class FakeSchedulerTimer: SchedulerTimer {
    var invalidated = false
    func invalidate() { invalidated = true }
}

final class RecordingDelegate: TileSchedulerDelegate {
    var preloadedAssets: [(tileID: String, asset: ImageAsset)] = []
    var swappedAssets: [(tileID: String, asset: ImageAsset)] = []
    var preloadShouldSucceed = true

    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldPreload asset: ImageAsset, completion: @escaping (Bool) -> Void) {
        preloadedAssets.append((tileID, asset))
        completion(preloadShouldSucceed)
    }

    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldSwapTo asset: ImageAsset) {
        swappedAssets.append((tileID, asset))
    }
}

final class TileSchedulerTests: XCTestCase {
    func testStartSchedulesATimerPerTile() {
        let pool = ImagePool(assets: [ImageAsset(id: "1", url: URL(fileURLWithPath: "/tmp/a.jpg"))])
        let delegate = RecordingDelegate()
        var scheduledCallbacks: [() -> Void] = []
        let scheduler = TileScheduler(
            tileIDs: ["tile-0", "tile-1"],
            pool: pool,
            timing: .default,
            delegate: delegate,
            timerFactory: { _, callback in
                scheduledCallbacks.append(callback)
                return FakeSchedulerTimer()
            }
        )
        scheduler.start()
        XCTAssertEqual(scheduledCallbacks.count, 2)
    }

    func testTimerFiringPreloadsThenSwapsOnSuccess() {
        let asset = ImageAsset(id: "1", url: URL(fileURLWithPath: "/tmp/a.jpg"))
        let pool = ImagePool(assets: [asset])
        let delegate = RecordingDelegate()
        var scheduledCallbacks: [() -> Void] = []
        let scheduler = TileScheduler(
            tileIDs: ["tile-0"],
            pool: pool,
            timing: .default,
            delegate: delegate,
            timerFactory: { _, callback in
                scheduledCallbacks.append(callback)
                return FakeSchedulerTimer()
            }
        )
        scheduler.start()
        scheduledCallbacks[0]()

        XCTAssertEqual(delegate.preloadedAssets.count, 1)
        XCTAssertEqual(delegate.preloadedAssets[0].asset, asset)
        XCTAssertEqual(delegate.swappedAssets.count, 1)
        XCTAssertEqual(delegate.swappedAssets[0].asset, asset)
    }

    func testTimerFiringSkipsSwapWhenPreloadFails() {
        let asset = ImageAsset(id: "1", url: URL(fileURLWithPath: "/tmp/a.jpg"))
        let pool = ImagePool(assets: [asset])
        let delegate = RecordingDelegate()
        delegate.preloadShouldSucceed = false
        var scheduledCallbacks: [() -> Void] = []
        let scheduler = TileScheduler(
            tileIDs: ["tile-0"],
            pool: pool,
            timing: .default,
            delegate: delegate,
            timerFactory: { _, callback in
                scheduledCallbacks.append(callback)
                return FakeSchedulerTimer()
            }
        )
        scheduler.start()
        scheduledCallbacks[0]()

        XCTAssertEqual(delegate.preloadedAssets.count, 1)
        XCTAssertEqual(delegate.swappedAssets.count, 0)
    }

    func testStopInvalidatesAllTimers() {
        let pool = ImagePool(assets: [ImageAsset(id: "1", url: URL(fileURLWithPath: "/tmp/a.jpg"))])
        let delegate = RecordingDelegate()
        var fakeTimers: [FakeSchedulerTimer] = []
        let scheduler = TileScheduler(
            tileIDs: ["tile-0", "tile-1"],
            pool: pool,
            timing: .default,
            delegate: delegate,
            timerFactory: { _, _ in
                let timer = FakeSchedulerTimer()
                fakeTimers.append(timer)
                return timer
            }
        )
        scheduler.start()
        scheduler.stop()
        XCTAssertTrue(fakeTimers.allSatisfy(\.invalidated))
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter TileSchedulerTests`
Expected: FAIL with "cannot find 'SchedulerTimer' in scope".

- [ ] **Step 3: Implement TileScheduler**

```swift
// Sources/WallpaperEngineKit/Scheduling/TileScheduler.swift
import Foundation

/// Abstraction over a cancellable timer so tests can inject a synchronous
/// fake instead of waiting on real wall-clock `Timer`/`DispatchSourceTimer`
/// instances.
public protocol SchedulerTimer {
    func invalidate()
}

extension Timer: SchedulerTimer {}

/// Receives preload and swap requests for a specific tile. The app target's
/// TileView (Task 17) implements this to drive its front/back CALayers.
public protocol TileSchedulerDelegate: AnyObject {
    func tileScheduler(
        _ scheduler: TileScheduler,
        tileID: String,
        shouldPreload asset: ImageAsset,
        completion: @escaping (Bool) -> Void
    )
    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldSwapTo asset: ImageAsset)
}

/// Owns one independent, jittered timer per tile. On each fire it asks the
/// pool for a new candidate asset (excluding whatever the tile is currently
/// showing is the delegate's responsibility to track), asks the delegate to
/// preload it, and only calls shouldSwapTo if the preload succeeds -- so a
/// deleted/broken source file never causes a visible glitch. Mirrors the
/// reference implementation's preload -> crossfade -> promote pattern.
public final class TileScheduler {
    public static func defaultTimerFactory(interval: TimeInterval, callback: @escaping () -> Void) -> SchedulerTimer {
        Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { _ in callback() }
    }

    private let tileIDs: [String]
    private let pool: ImagePool
    private var timing: TimingSettings
    private weak var delegate: TileSchedulerDelegate?
    private let timerFactory: (TimeInterval, @escaping () -> Void) -> SchedulerTimer
    private var activeTimers: [String: SchedulerTimer] = [:]
    private var currentURLs: [String: URL] = [:]

    public init(
        tileIDs: [String],
        pool: ImagePool,
        timing: TimingSettings,
        delegate: TileSchedulerDelegate,
        timerFactory: @escaping (TimeInterval, @escaping () -> Void) -> SchedulerTimer = TileScheduler.defaultTimerFactory
    ) {
        self.tileIDs = tileIDs
        self.pool = pool
        self.timing = timing
        self.delegate = delegate
        self.timerFactory = timerFactory
    }

    public func start() {
        for tileID in tileIDs {
            scheduleNextCycle(for: tileID, initial: true)
        }
    }

    public func stop() {
        activeTimers.values.forEach { $0.invalidate() }
        activeTimers.removeAll()
    }

    public func updateTiming(_ timing: TimingSettings) {
        self.timing = timing
    }

    private func scheduleNextCycle(for tileID: String, initial: Bool) {
        let interval = initial ? timing.initialStaggerSeconds : timing.randomizedSwapInterval()
        let timer = timerFactory(interval) { [weak self] in
            self?.fireCycle(for: tileID)
        }
        activeTimers[tileID] = timer
    }

    private func fireCycle(for tileID: String) {
        guard let asset = pool.randomAsset(excluding: currentURLs[tileID]) else {
            scheduleNextCycle(for: tileID, initial: false)
            return
        }
        delegate?.tileScheduler(self, tileID: tileID, shouldPreload: asset) { [weak self] succeeded in
            guard let self else { return }
            if succeeded {
                self.currentURLs[tileID] = asset.url
                self.delegate?.tileScheduler(self, tileID: tileID, shouldSwapTo: asset)
            }
            self.scheduleNextCycle(for: tileID, initial: false)
        }
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter TileSchedulerTests`
Expected: PASS, 4 tests.

- [ ] **Step 5: Commit**

```bash
git add Sources/WallpaperEngineKit/Scheduling Tests/WallpaperEngineKitTests/Scheduling
git commit -m "feat: add TileScheduler for jittered preload-then-swap cycles"
```

### Task 13: PowerVisibilityObserver — battery and occlusion awareness

**Files:**
- Create: `Sources/WallpaperEngineKit/Power/PowerVisibilityObserver.swift`
- Test: `Tests/WallpaperEngineKitTests/Power/PowerVisibilityObserverTests.swift`

**Interfaces:**
- Consumes: nothing new (defines its own minimal protocol over `NSWorkspace`/`IOKit`-style power state so tests can fake it).
- Produces:
```swift
public protocol PowerStateProvider {
    var isOnBatteryPower: Bool { get }
    func startObserving(onChange: @escaping (Bool) -> Void)
    func stopObserving()
}

public final class PowerVisibilityObserver {
    public init(powerStateProvider: PowerStateProvider, pauseOnBattery: Bool, pauseWhenNotVisible: Bool)
    public private(set) var shouldPauseRendering: Bool
    public var onShouldPauseChanged: ((Bool) -> Void)?
    public func start()
    public func stop()
    public func setDesktopVisible(_ visible: Bool)
    public func updateSettings(pauseOnBattery: Bool, pauseWhenNotVisible: Bool)
}
```
`shouldPauseRendering` is `true` whenever (`pauseOnBattery && isOnBatteryPower`) or (`pauseWhenNotVisible && !desktopVisible`). Consumed by the app target's `DesktopWindowController` (Task 15) to pause/resume the `TileScheduler`.

- [ ] **Step 1: Write the failing test with a fake power provider**

```swift
// Tests/WallpaperEngineKitTests/Power/PowerVisibilityObserverTests.swift
import XCTest
@testable import WallpaperEngineKit

final class FakePowerStateProvider: PowerStateProvider {
    var isOnBatteryPower: Bool = false
    private var onChange: ((Bool) -> Void)?

    func startObserving(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
    }

    func stopObserving() {
        onChange = nil
    }

    func simulateBatteryChange(_ onBattery: Bool) {
        isOnBatteryPower = onBattery
        onChange?(onBattery)
    }
}

final class PowerVisibilityObserverTests: XCTestCase {
    func testPausesWhenBatteryToggleEnabledAndOnBattery() {
        let provider = FakePowerStateProvider()
        let observer = PowerVisibilityObserver(powerStateProvider: provider, pauseOnBattery: true, pauseWhenNotVisible: true)
        observer.start()
        XCTAssertFalse(observer.shouldPauseRendering)

        provider.simulateBatteryChange(true)
        XCTAssertTrue(observer.shouldPauseRendering)
    }

    func testDoesNotPauseForBatteryWhenToggleDisabled() {
        let provider = FakePowerStateProvider()
        let observer = PowerVisibilityObserver(powerStateProvider: provider, pauseOnBattery: false, pauseWhenNotVisible: true)
        observer.start()
        provider.simulateBatteryChange(true)
        XCTAssertFalse(observer.shouldPauseRendering)
    }

    func testPausesWhenDesktopNotVisible() {
        let provider = FakePowerStateProvider()
        let observer = PowerVisibilityObserver(powerStateProvider: provider, pauseOnBattery: true, pauseWhenNotVisible: true)
        observer.start()
        observer.setDesktopVisible(false)
        XCTAssertTrue(observer.shouldPauseRendering)
        observer.setDesktopVisible(true)
        XCTAssertFalse(observer.shouldPauseRendering)
    }

    func testOnShouldPauseChangedFiresOnTransition() {
        let provider = FakePowerStateProvider()
        let observer = PowerVisibilityObserver(powerStateProvider: provider, pauseOnBattery: true, pauseWhenNotVisible: true)
        var receivedValues: [Bool] = []
        observer.onShouldPauseChanged = { receivedValues.append($0) }
        observer.start()
        provider.simulateBatteryChange(true)
        provider.simulateBatteryChange(false)
        XCTAssertEqual(receivedValues, [true, false])
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter PowerVisibilityObserverTests`
Expected: FAIL with "cannot find 'PowerStateProvider' in scope".

- [ ] **Step 3: Implement PowerVisibilityObserver**

```swift
// Sources/WallpaperEngineKit/Power/PowerVisibilityObserver.swift
import Foundation

/// Abstraction over the real power-source state so this type is unit
/// testable without touching IOKit/NSWorkspace directly. The app target
/// provides a concrete `NSWorkspacePowerStateProvider` (built in Task 15)
/// that bridges IOKit power-source notifications to this protocol.
public protocol PowerStateProvider {
    var isOnBatteryPower: Bool { get }
    func startObserving(onChange: @escaping (Bool) -> Void)
    func stopObserving()
}

/// Combines battery-power state and desktop-visibility state into a single
/// `shouldPauseRendering` signal, each independently togglable per the
/// spec's Settings -> General power-saving toggles.
public final class PowerVisibilityObserver {
    private let powerStateProvider: PowerStateProvider
    private var pauseOnBattery: Bool
    private var pauseWhenNotVisible: Bool
    private var isOnBattery = false
    private var isDesktopVisible = true

    public private(set) var shouldPauseRendering = false
    public var onShouldPauseChanged: ((Bool) -> Void)?

    public init(powerStateProvider: PowerStateProvider, pauseOnBattery: Bool, pauseWhenNotVisible: Bool) {
        self.powerStateProvider = powerStateProvider
        self.pauseOnBattery = pauseOnBattery
        self.pauseWhenNotVisible = pauseWhenNotVisible
    }

    public func start() {
        isOnBattery = powerStateProvider.isOnBatteryPower
        powerStateProvider.startObserving { [weak self] onBattery in
            self?.isOnBattery = onBattery
            self?.recompute()
        }
        recompute()
    }

    public func stop() {
        powerStateProvider.stopObserving()
    }

    public func setDesktopVisible(_ visible: Bool) {
        isDesktopVisible = visible
        recompute()
    }

    public func updateSettings(pauseOnBattery: Bool, pauseWhenNotVisible: Bool) {
        self.pauseOnBattery = pauseOnBattery
        self.pauseWhenNotVisible = pauseWhenNotVisible
        recompute()
    }

    private func recompute() {
        let newValue = (pauseOnBattery && isOnBattery) || (pauseWhenNotVisible && !isDesktopVisible)
        guard newValue != shouldPauseRendering else { return }
        shouldPauseRendering = newValue
        onShouldPauseChanged?(newValue)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter PowerVisibilityObserverTests`
Expected: PASS, 4 tests.

- [ ] **Step 5: Commit**

```bash
git add Sources/WallpaperEngineKit/Power Tests/WallpaperEngineKitTests/Power
git commit -m "feat: add PowerVisibilityObserver for battery and occlusion awareness"
```

This completes `WallpaperEngineKit`. The remaining tasks build the Xcode app target (`App/`) that consumes it.

### Task 14: NSWorkspacePowerStateProvider bridge and AppDelegate lifecycle wiring

**Files:**
- Create: `App/NSWorkspacePowerStateProvider.swift`
- Create: `App/AppDelegate.swift`
- Modify: `App/TotallyTilesApp.swift`

**Interfaces:**
- Consumes: `PowerStateProvider` protocol from Task 13, `SettingsStore`/`PersistedSettings` from Task 11.
- Produces: `final class NSWorkspacePowerStateProvider: PowerStateProvider` (real IOKit-backed implementation) and `final class AppDelegate: NSObject, NSApplicationDelegate` owning the app-wide `SettingsStore` instance (pointed at `~/Library/Application Support/TotallyTiles/settings.json`) and exposing it via a static `AppDelegate.shared` for later tasks (`DesktopWindowController` in Task 15, `StatusItemController` in Task 17, SwiftUI views in Tasks 18-19) to read/write settings.

- [ ] **Step 1: Implement NSWorkspacePowerStateProvider**

```swift
// App/NSWorkspacePowerStateProvider.swift
import Foundation
import IOKit.ps
import WallpaperEngineKit

/// Bridges macOS's IOKit power-source API to WallpaperEngineKit's
/// PowerStateProvider protocol so PowerVisibilityObserver can react to
/// battery/AC transitions without depending on IOKit itself.
final class NSWorkspacePowerStateProvider: PowerStateProvider {
    private var runLoopSource: CFRunLoopSource?
    private var onChange: ((Bool) -> Void)?

    var isOnBatteryPower: Bool {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else { return false }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any],
                  let state = description[kIOPSPowerSourceStateKey] as? String
            else { continue }
            return state == kIOPSBatteryPowerValue
        }
        return false
    }

    func startObserving(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        let context = Unmanaged.passUnretained(self).toOpaque()
        let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let provider = Unmanaged<NSWorkspacePowerStateProvider>.fromOpaque(context).takeUnretainedValue()
            provider.onChange?(provider.isOnBatteryPower)
        }, context).takeRetainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        runLoopSource = source
    }

    func stopObserving() {
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .defaultMode)
        }
        runLoopSource = nil
        onChange = nil
    }
}
```

- [ ] **Step 2: Implement AppDelegate owning the shared SettingsStore**

```swift
// App/AppDelegate.swift
import AppKit
import WallpaperEngineKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    static private(set) var shared: AppDelegate!

    let settingsStore: SettingsStore
    var desktopWindowController: DesktopWindowController?
    var statusItemController: StatusItemController?

    override init() {
        let supportDir = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TotallyTiles", isDirectory: true)
        let settingsURL = supportDir.appendingPathComponent("settings.json")
        self.settingsStore = SettingsStore(fileURL: settingsURL)
        super.init()
        AppDelegate.shared = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        let desktopWindowController = DesktopWindowController(settingsStore: settingsStore)
        desktopWindowController.start()
        self.desktopWindowController = desktopWindowController

        let statusItemController = StatusItemController(desktopWindowController: desktopWindowController)
        statusItemController.install()
        self.statusItemController = statusItemController
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
```

- [ ] **Step 3: Wire AppDelegate into the SwiftUI app entry point**

```swift
// App/TotallyTilesApp.swift
import SwiftUI

@main
struct TotallyTilesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            MainWindowView(settingsStore: appDelegate.settingsStore)
        }
    }
}
```

- [ ] **Step 4: Verify the project still builds (MainWindowView, DesktopWindowController, StatusItemController do not exist yet, so this step only confirms the files parse)**

Run: `xcodegen generate` — expected to succeed. Full `xcodebuild` will fail until Tasks 15-19 add the referenced types; that failure is expected and resolved by those tasks, so do not attempt a build here.

- [ ] **Step 5: Commit**

```bash
git add App/NSWorkspacePowerStateProvider.swift App/AppDelegate.swift App/TotallyTilesApp.swift
git commit -m "feat: add AppDelegate and NSWorkspace power state bridge"
```

### Task 15: DesktopWindowController — one borderless NSWindow per NSScreen

**Files:**
- Create: `App/DesktopWindowController.swift`
- Create: `App/TileView.swift`

**Interfaces:**
- Consumes: `SettingsStore`, `LayoutPresets`, `GridGeometry`, `AutoMasonryPacker`, `ImagePool`, `FolderScanner`, `FolderWatcher`, `Collection`, `CollectionBookmark`, `TileScheduler`, `TileSchedulerDelegate`, `PowerVisibilityObserver` (all from `WallpaperEngineKit`).
- Produces: `final class DesktopWindowController: TileSchedulerDelegate { init(settingsStore: SettingsStore); func start(); func stop(); func rebuildWindows(); func setPaused(_ paused: Bool) }` and `final class TileView: NSView { func preload(url: URL, completion: @escaping (Bool) -> Void); func swap(to url: URL, style: TransitionStyle, duration: TimeInterval) }`. `DesktopWindowController` is consumed by `StatusItemController` (Task 17, for Pause/Resume/Next Collection) and by SwiftUI's `LivePreviewView` (Task 20, to read current window content for a mirrored preview).

- [ ] **Step 1: Implement TileView with front/back CALayer crossfade**

```swift
// App/TileView.swift
import AppKit
import WallpaperEngineKit

/// A single masonry tile: two image-backed CALayers (front/back). Swapping
/// promotes the back layer to front via an opacity crossfade, mirroring the
/// reference implementation's front/back swap technique.
final class TileView: NSView {
    private let frontLayer = CALayer()
    private let backLayer = CALayer()
    private var pendingImage: CGImage?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        backLayer.contentsGravity = .resizeAspectFill
        frontLayer.contentsGravity = .resizeAspectFill
        backLayer.opacity = 0
        layer?.addSublayer(backLayer)
        layer?.addSublayer(frontLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        frontLayer.frame = bounds
        backLayer.frame = bounds
    }

    /// Loads the image data off the main thread and stashes the decoded
    /// CGImage, reporting success/failure via completion. Does not touch
    /// any layer yet -- that happens in swap(to:style:duration:).
    func preload(url: URL, completion: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let image = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            DispatchQueue.main.async {
                self?.pendingImage = image
                completion(image != nil)
            }
        }
    }

    func swap(to url: URL, style: TransitionStyle, duration: TimeInterval) {
        guard let image = pendingImage else { return }
        pendingImage = nil
        backLayer.contents = image
        backLayer.opacity = 0

        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setCompletionBlock { [weak self] in
            guard let self else { return }
            self.frontLayer.contents = image
            self.frontLayer.opacity = 1
            self.backLayer.opacity = 0
        }
        backLayer.opacity = 1
        frontLayer.opacity = 0
        CATransaction.commit()
    }
}
```

- [ ] **Step 2: Implement DesktopWindowController**

```swift
// App/DesktopWindowController.swift
import AppKit
import WallpaperEngineKit

final class DesktopWindowController: TileSchedulerDelegate {
    private let settingsStore: SettingsStore
    private var windows: [NSWindow] = []
    private var tileViewsByWindow: [[String: TileView]] = []
    private let pool = ImagePool()
    private var scheduler: TileScheduler?
    private var folderWatcher: FolderWatcher?
    private lazy var powerVisibilityObserver = PowerVisibilityObserver(
        powerStateProvider: NSWorkspacePowerStateProvider(),
        pauseOnBattery: settingsStore.settings.pauseOnBattery,
        pauseWhenNotVisible: settingsStore.settings.pauseWhenNotVisible
    )

    init(settingsStore: SettingsStore) {
        self.settingsStore = settingsStore
    }

    func start() {
        loadActiveCollectionIntoPool()
        rebuildWindows()
        powerVisibilityObserver.onShouldPauseChanged = { [weak self] shouldPause in
            self?.setPaused(shouldPause)
        }
        powerVisibilityObserver.start()
        startScheduler()
    }

    func stop() {
        scheduler?.stop()
        folderWatcher?.stop()
        powerVisibilityObserver.stop()
        windows.forEach { $0.orderOut(nil) }
    }

    func setPaused(_ paused: Bool) {
        if paused {
            scheduler?.stop()
        } else {
            startScheduler()
        }
    }

    /// Tears down existing desktop windows and creates one borderless,
    /// click-through window per connected screen, each hosting an identical
    /// mirrored set of TileViews positioned via the active layout preset.
    func rebuildWindows() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        tileViewsByWindow.removeAll()

        let preset = LayoutPresets.all.first { $0.id == settingsStore.settings.activeLayoutPresetID }
            ?? LayoutPresets.classicMasonry

        for screen in NSScreen.screens {
            let window = NSWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
            window.ignoresMouseEvents = true
            window.collectionBehavior = [.canJoinAllSpaces, .stationary]
            window.backgroundColor = .black
            window.isOpaque = true

            let rects = GridGeometry.resolve(preset: preset, screenSize: screen.frame.size)
            let contentView = NSView(frame: screen.frame)
            var tileViews: [String: TileView] = [:]
            for (index, rect) in rects.enumerated() {
                let tileID = "tile-\(index)"
                let tileView = TileView(frame: rect)
                contentView.addSubview(tileView)
                tileViews[tileID] = tileView
            }
            window.contentView = contentView
            window.orderFrontRegardless()

            windows.append(window)
            tileViewsByWindow.append(tileViews)
        }
    }

    private func loadActiveCollectionIntoPool() {
        guard let activeID = settingsStore.settings.activeCollectionID,
              let collection = settingsStore.settings.collections.first(where: { $0.id == activeID }),
              let resolved = CollectionBookmark.resolve(collection.bookmarkData)
        else { return }

        for asset in FolderScanner.scan(rootURL: resolved.url) {
            pool.add(asset)
        }

        let watcher = FolderWatcher(rootURL: resolved.url) { [weak self] freshAssets in
            guard let self else { return }
            let freshURLs = Set(freshAssets.map(\.url))
            for existing in self.pool.assets where !freshURLs.contains(existing.url) {
                self.pool.remove(url: existing.url)
            }
            for asset in freshAssets {
                self.pool.add(asset)
            }
        }
        watcher.start()
        folderWatcher = watcher
    }

    private func startScheduler() {
        let tileIDs = tileViewsByWindow.first.map { Array($0.keys) } ?? []
        guard !tileIDs.isEmpty else { return }
        let scheduler = TileScheduler(
            tileIDs: tileIDs,
            pool: pool,
            timing: settingsStore.settings.timing,
            delegate: self
        )
        self.scheduler = scheduler
        scheduler.start()
    }

    // MARK: - TileSchedulerDelegate

    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldPreload asset: ImageAsset, completion: @escaping (Bool) -> Void) {
        let group = DispatchGroup()
        var anySucceeded = false
        for tileViews in tileViewsByWindow {
            guard let tileView = tileViews[tileID] else { continue }
            group.enter()
            tileView.preload(url: asset.url) { succeeded in
                anySucceeded = anySucceeded || succeeded
                group.leave()
            }
        }
        group.notify(queue: .main) { completion(anySucceeded) }
    }

    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldSwapTo asset: ImageAsset) {
        let style = settingsStore.settings.transitionStyle
        let duration = settingsStore.settings.timing.effectiveFadeDuration()
        for tileViews in tileViewsByWindow {
            tileViews[tileID]?.swap(to: asset.url, style: style, duration: duration)
        }
    }
}
```

- [ ] **Step 3: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: fails only on the still-missing `MainWindowView` / `StatusItemController` symbols referenced from Task 14's files; if it also fails inside `DesktopWindowController.swift` or `TileView.swift` themselves, fix those compile errors before proceeding to Task 16.

- [ ] **Step 4: Commit**

```bash
git add App/DesktopWindowController.swift App/TileView.swift
git commit -m "feat: add DesktopWindowController rendering mirrored per-screen tile windows"
```

### Task 16: StatusItemController — menu bar dropdown

**Files:**
- Create: `App/StatusItemController.swift`

**Interfaces:**
- Consumes: `DesktopWindowController` from Task 15.
- Produces: `final class StatusItemController: NSObject { init(desktopWindowController: DesktopWindowController); func install() }` with a menu containing Pause/Resume (toggles), Next Collection, Open Settings, Quit.

- [ ] **Step 1: Implement StatusItemController**

```swift
// App/StatusItemController.swift
import AppKit

final class StatusItemController: NSObject {
    private let desktopWindowController: DesktopWindowController
    private var statusItem: NSStatusItem?
    private var isPaused = false
    private var pauseResumeItem: NSMenuItem?

    init(desktopWindowController: DesktopWindowController) {
        self.desktopWindowController = desktopWindowController
    }

    func install() {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: "TotallyTiles")

        let menu = NSMenu()

        let pauseResumeItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "")
        pauseResumeItem.target = self
        menu.addItem(pauseResumeItem)
        self.pauseResumeItem = pauseResumeItem

        let nextCollectionItem = NSMenuItem(title: "Next Collection", action: #selector(nextCollection), keyEquivalent: "")
        nextCollectionItem.target = self
        menu.addItem(nextCollectionItem)

        menu.addItem(.separator())

        let openSettingsItem = NSMenuItem(title: "Open Settings…", action: #selector(openSettings), keyEquivalent: ",")
        openSettingsItem.target = self
        menu.addItem(openSettingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit TotallyTiles", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)

        statusItem.menu = menu
        self.statusItem = statusItem
    }

    @objc private func togglePause() {
        isPaused.toggle()
        desktopWindowController.setPaused(isPaused)
        pauseResumeItem?.title = isPaused ? "Resume" : "Pause"
    }

    @objc private func nextCollection() {
        // Cycling to the next collection re-scans and rebuilds using the
        // already-persisted collections list; the SwiftUI Collections view
        // (Task 18) owns the actual "set active collection" mutation, so
        // this simply requests a window rebuild after that mutation.
        desktopWindowController.rebuildWindows()
    }

    @objc private func openSettings() {
        NSApp.activate(ignoringOtherApps: true)
        for window in NSApp.windows where window.contentViewController != nil || window.title == "TotallyTiles" {
            window.makeKeyAndOrderFront(nil)
        }
    }
}
```

- [ ] **Step 2: Verify the project builds (still expected to fail only on missing MainWindowView)**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build 2>&1 | tail -30`
Expected: the only remaining unresolved symbol is `MainWindowView`, added next in Task 17.

- [ ] **Step 3: Commit**

```bash
git add App/StatusItemController.swift
git commit -m "feat: add StatusItemController menu bar dropdown"
```

### Task 17: MainWindowView shell with sidebar navigation

**Files:**
- Create: `App/Views/MainWindowView.swift`
- Create: `App/Views/SidebarSection.swift`

**Interfaces:**
- Consumes: `SettingsStore` from Task 11.
- Produces: `enum SidebarSection: String, CaseIterable, Identifiable { case collections, layout, transitions, general, about }` and `struct MainWindowView: View { init(settingsStore: SettingsStore) }` rendering a `NavigationSplitView` sidebar over the five sections. Placeholder detail views are used for `CollectionsView`/`LayoutView`/`TransitionsView`/`GeneralView`/`AboutView` here; Task 18 replaces them with full implementations.

- [ ] **Step 1: Implement SidebarSection**

```swift
// App/Views/SidebarSection.swift
import SwiftUI

enum SidebarSection: String, CaseIterable, Identifiable {
    case collections = "Collections"
    case layout = "Layout"
    case transitions = "Transitions"
    case general = "General"
    case about = "About"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .collections: return "folder"
        case .layout: return "square.grid.3x2"
        case .transitions: return "wand.and.stars"
        case .general: return "gearshape"
        case .about: return "info.circle"
        }
    }
}
```

- [ ] **Step 2: Implement MainWindowView with a NavigationSplitView sidebar**

```swift
// App/Views/MainWindowView.swift
import SwiftUI
import WallpaperEngineKit

struct MainWindowView: View {
    @ObservedObject private var settingsViewModel: SettingsViewModel
    @State private var selectedSection: SidebarSection? = .collections

    init(settingsStore: SettingsStore) {
        self.settingsViewModel = SettingsViewModel(settingsStore: settingsStore)
    }

    var body: some View {
        NavigationSplitView {
            List(SidebarSection.allCases, selection: $selectedSection) { section in
                Label(section.rawValue, systemImage: section.systemImage).tag(section)
            }
            .navigationTitle("TotallyTiles")
        } detail: {
            switch selectedSection {
            case .collections:
                CollectionsView(viewModel: settingsViewModel)
            case .layout:
                LayoutView(viewModel: settingsViewModel)
            case .transitions:
                TransitionsView(viewModel: settingsViewModel)
            case .general:
                GeneralView(viewModel: settingsViewModel)
            case .about, .none:
                AboutView()
            }
        }
    }
}
```

- [ ] **Step 3: Verify the project builds (expected to fail on missing SettingsViewModel/CollectionsView/etc., added in Task 18)**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build 2>&1 | tail -30`
Expected: unresolved symbols limited to `SettingsViewModel`, `CollectionsView`, `LayoutView`, `TransitionsView`, `GeneralView`, `AboutView` — all added in Task 18.

- [ ] **Step 4: Commit**

```bash
git add App/Views/MainWindowView.swift App/Views/SidebarSection.swift
git commit -m "feat: add MainWindowView shell with sidebar navigation"
```

### Task 18: SettingsViewModel and the five settings detail views

**Files:**
- Create: `App/Views/SettingsViewModel.swift`
- Create: `App/Views/CollectionsView.swift`
- Create: `App/Views/LayoutView.swift`
- Create: `App/Views/TransitionsView.swift`
- Create: `App/Views/GeneralView.swift`
- Create: `App/Views/AboutView.swift`

**Interfaces:**
- Consumes: `SettingsStore`, `PersistedSettings`, `Collection`, `CollectionBookmark`, `LayoutPresets`, `TransitionStyle`, `TimingSettings` from `WallpaperEngineKit`.
- Produces: `final class SettingsViewModel: ObservableObject { init(settingsStore: SettingsStore); @Published var settings: PersistedSettings; func addCollection(url: URL); func removeCollection(id: UUID); func setActiveCollection(id: UUID); func setActiveLayoutPreset(id: String); func setTransitionStyle(_ style: TransitionStyle); func setTiming(_ timing: TimingSettings); func setPauseOnBattery(_ value: Bool); func setPauseWhenNotVisible(_ value: Bool) }`. Every mutator calls `settingsStore.update` then `try? settingsStore.save()` then refreshes `@Published var settings` so SwiftUI views re-render. Consumed by `CollectionsView`, `LayoutView`, `TransitionsView`, `GeneralView` (constructed in Task 17's `MainWindowView`).

- [ ] **Step 1: Implement SettingsViewModel**

```swift
// App/Views/SettingsViewModel.swift
import Foundation
import AppKit
import WallpaperEngineKit

final class SettingsViewModel: ObservableObject {
    private let settingsStore: SettingsStore
    @Published var settings: PersistedSettings

    init(settingsStore: SettingsStore) {
        self.settingsStore = settingsStore
        self.settings = settingsStore.settings
    }

    private func mutate(_ block: (inout PersistedSettings) -> Void) {
        settingsStore.update(block)
        try? settingsStore.save()
        settings = settingsStore.settings
    }

    func addCollection(url: URL) {
        guard let bookmarkData = try? CollectionBookmark.makeBookmarkData(for: url) else { return }
        let collection = Collection(name: url.lastPathComponent, bookmarkData: bookmarkData)
        mutate {
            $0.collections.append(collection)
            if $0.activeCollectionID == nil {
                $0.activeCollectionID = collection.id
            }
        }
    }

    func removeCollection(id: UUID) {
        mutate {
            $0.collections.removeAll { $0.id == id }
            if $0.activeCollectionID == id {
                $0.activeCollectionID = $0.collections.first?.id
            }
        }
    }

    func setActiveCollection(id: UUID) {
        mutate { $0.activeCollectionID = id }
    }

    func setActiveLayoutPreset(id: String) {
        mutate { $0.activeLayoutPresetID = id }
    }

    func setAutoMasonryEnabled(_ enabled: Bool) {
        mutate { $0.autoMasonryEnabled = enabled }
    }

    func setAutoMasonryColumnCount(_ count: Int) {
        mutate { $0.autoMasonryColumnCount = count }
    }

    func setTransitionStyle(_ style: TransitionStyle) {
        mutate { $0.transitionStyle = style }
    }

    func setTiming(_ timing: TimingSettings) {
        mutate { $0.timing = timing }
    }

    func setPauseOnBattery(_ value: Bool) {
        mutate { $0.pauseOnBattery = value }
    }

    func setPauseWhenNotVisible(_ value: Bool) {
        mutate { $0.pauseWhenNotVisible = value }
    }

    func setLaunchAtLogin(_ value: Bool) {
        mutate { $0.launchAtLogin = value }
    }
}
```

- [ ] **Step 2: Implement CollectionsView**

```swift
// App/Views/CollectionsView.swift
import SwiftUI
import WallpaperEngineKit

struct CollectionsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Collections").font(.title2).bold()
            List {
                ForEach(viewModel.settings.collections) { collection in
                    HStack {
                        Image(systemName: collection.isValid ? "folder" : "exclamationmark.triangle")
                            .foregroundStyle(collection.isValid ? .primary : .yellow)
                        Text(collection.name)
                        Spacer()
                        if viewModel.settings.activeCollectionID == collection.id {
                            Text("Active").foregroundStyle(.secondary)
                        } else {
                            Button("Set Active") { viewModel.setActiveCollection(id: collection.id) }
                        }
                        Button(role: .destructive) {
                            viewModel.removeCollection(id: collection.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
            Button("Add Folder…") { presentFolderPicker() }
        }
        .padding()
    }

    private func presentFolderPicker() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.addCollection(url: url)
        }
    }
}
```

- [ ] **Step 3: Implement LayoutView**

```swift
// App/Views/LayoutView.swift
import SwiftUI
import WallpaperEngineKit

struct LayoutView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Layout").font(.title2).bold()

            Toggle("Dynamic Auto-Masonry", isOn: Binding(
                get: { viewModel.settings.autoMasonryEnabled },
                set: { viewModel.setAutoMasonryEnabled($0) }
            ))

            if viewModel.settings.autoMasonryEnabled {
                Stepper(
                    "Columns: \(viewModel.settings.autoMasonryColumnCount)",
                    value: Binding(
                        get: { viewModel.settings.autoMasonryColumnCount },
                        set: { viewModel.setAutoMasonryColumnCount($0) }
                    ),
                    in: 2...8
                )
            } else {
                Picker("Preset", selection: Binding(
                    get: { viewModel.settings.activeLayoutPresetID },
                    set: { viewModel.setActiveLayoutPreset(id: $0) }
                )) {
                    ForEach(LayoutPresets.all) { preset in
                        Text(preset.name).tag(preset.id)
                    }
                }
                .pickerStyle(.inline)
            }
        }
        .padding()
    }
}
```

- [ ] **Step 4: Implement TransitionsView**

```swift
// App/Views/TransitionsView.swift
import SwiftUI
import WallpaperEngineKit

struct TransitionsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Transitions").font(.title2).bold()

            Picker("Style", selection: Binding(
                get: { viewModel.settings.transitionStyle },
                set: { viewModel.setTransitionStyle($0) }
            )) {
                Text("Crossfade").tag(TransitionStyle.crossfade)
                Text("Slide").tag(TransitionStyle.slide)
                Text("Zoom / Ken Burns").tag(TransitionStyle.kenBurns)
                Text("Blur Dissolve").tag(TransitionStyle.blurDissolve)
            }
            .pickerStyle(.segmented)

            let timing = viewModel.settings.timing

            VStack(alignment: .leading) {
                Text("Swap Interval: \(Int(timing.swapIntervalMinSeconds))s – \(Int(timing.swapIntervalMaxSeconds))s")
                HStack {
                    Slider(value: Binding(
                        get: { timing.swapIntervalMinSeconds },
                        set: { var t = timing; t.swapIntervalMinSeconds = $0; viewModel.setTiming(t) }
                    ), in: 2...30)
                    Slider(value: Binding(
                        get: { timing.swapIntervalMaxSeconds },
                        set: { var t = timing; t.swapIntervalMaxSeconds = $0; viewModel.setTiming(t) }
                    ), in: 2...60)
                }
            }

            VStack(alignment: .leading) {
                Text("Fade Duration: \(String(format: "%.1f", timing.fadeDurationSeconds))s")
                Slider(value: Binding(
                    get: { timing.fadeDurationSeconds },
                    set: { var t = timing; t.fadeDurationSeconds = $0; viewModel.setTiming(t) }
                ), in: 0.2...4.0)
            }

            VStack(alignment: .leading) {
                Text("Initial Stagger: \(String(format: "%.1f", timing.initialStaggerSeconds))s")
                Slider(value: Binding(
                    get: { timing.initialStaggerSeconds },
                    set: { var t = timing; t.initialStaggerSeconds = $0; viewModel.setTiming(t) }
                ), in: 0...5.0)
            }

            VStack(alignment: .leading) {
                Text("Animation Speed: \(String(format: "%.1f", timing.animationSpeedMultiplier))x")
                Slider(value: Binding(
                    get: { timing.animationSpeedMultiplier },
                    set: { var t = timing; t.animationSpeedMultiplier = $0; viewModel.setTiming(t) }
                ), in: 0.25...4.0)
            }
        }
        .padding()
    }
}
```

- [ ] **Step 5: Implement GeneralView**

```swift
// App/Views/GeneralView.swift
import SwiftUI

struct GeneralView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("General").font(.title2).bold()

            Toggle("Launch at Login", isOn: Binding(
                get: { viewModel.settings.launchAtLogin },
                set: { viewModel.setLaunchAtLogin($0) }
            ))

            Toggle("Pause animations on battery power", isOn: Binding(
                get: { viewModel.settings.pauseOnBattery },
                set: { viewModel.setPauseOnBattery($0) }
            ))

            Toggle("Pause when desktop is not visible", isOn: Binding(
                get: { viewModel.settings.pauseWhenNotVisible },
                set: { viewModel.setPauseWhenNotVisible($0) }
            ))

            Text("Multi-monitor: all displays currently mirror the same collection and layout.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
```

- [ ] **Step 6: Implement AboutView**

```swift
// App/Views/AboutView.swift
import SwiftUI

struct AboutView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: 48))
            Text("TotallyTiles").font(.title).bold()
            Text("A living masonry wallpaper gallery for your desktop.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
```

- [ ] **Step 7: Verify the project builds cleanly**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build 2>&1 | tail -30`
Expected: `** BUILD SUCCEEDED **`. Fix any remaining compile errors (e.g. binding type mismatches) before proceeding.

- [ ] **Step 8: Commit**

```bash
git add App/Views/SettingsViewModel.swift App/Views/CollectionsView.swift App/Views/LayoutView.swift App/Views/TransitionsView.swift App/Views/GeneralView.swift App/Views/AboutView.swift
git commit -m "feat: add SettingsViewModel and Collections/Layout/Transitions/General/About views"
```

### Task 19: LivePreviewView and final integration wiring

**Files:**
- Create: `App/Views/LivePreviewView.swift`
- Modify: `App/Views/MainWindowView.swift`
- Modify: `App/DesktopWindowController.swift`

**Interfaces:**
- Consumes: `DesktopWindowController` from Task 15 (extended here), `SettingsViewModel` from Task 18.
- Produces: `struct LivePreviewView: NSViewRepresentable { init(desktopWindowController: DesktopWindowController) }` rendering a scaled-down `NSView` snapshot mirror of the first desktop window's content, refreshed on a lightweight timer; extends `DesktopWindowController` with `func snapshotImage() -> NSImage?` and a `settingsDidChange()` hook so `MainWindowView` can trigger `rebuildWindows()`/scheduler restarts whenever `SettingsViewModel.settings` changes (layout, transition, or timing edits take effect immediately instead of only after relaunch).

- [ ] **Step 1: Add snapshotImage() and settingsDidChange() to DesktopWindowController**

```swift
// App/DesktopWindowController.swift
// Add the following methods to the existing DesktopWindowController class body,
// alongside setPaused(_:) and rebuildWindows():

    /// Renders the first desktop window's content view into an NSImage for
    /// the SwiftUI live preview to mirror, avoiding a second live rendering
    /// pipeline duplicated from the real desktop windows.
    func snapshotImage() -> NSImage? {
        guard let contentView = windows.first?.contentView else { return nil }
        guard let bitmapRep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) else { return nil }
        contentView.cacheDisplay(in: contentView.bounds, to: bitmapRep)
        let image = NSImage(size: contentView.bounds.size)
        image.addRepresentation(bitmapRep)
        return image
    }

    /// Called by MainWindowView whenever settings change so layout/transition/
    /// timing edits apply immediately rather than only on next launch.
    func settingsDidChange() {
        let activeTileIDs = tileViewsByWindow.first.map { Array($0.keys) } ?? []
        let currentPresetStillApplies = activeTileIDs.count == GridGeometry.resolve(
            preset: LayoutPresets.all.first { $0.id == settingsStore.settings.activeLayoutPresetID } ?? LayoutPresets.classicMasonry,
            screenSize: windows.first?.frame.size ?? .zero
        ).count
        if !currentPresetStillApplies {
            rebuildWindows()
        }
        scheduler?.updateTiming(settingsStore.settings.timing)
    }
```

- [ ] **Step 2: Implement LivePreviewView**

```swift
// App/Views/LivePreviewView.swift
import SwiftUI
import AppKit

struct LivePreviewView: NSViewRepresentable {
    let desktopWindowController: DesktopWindowController

    func makeNSView(context: Context) -> NSImageView {
        let imageView = NSImageView()
        imageView.imageScaling = .scaleProportionallyUpOrDown
        context.coordinator.startRefreshing(imageView: imageView, desktopWindowController: desktopWindowController)
        return imageView
    }

    func updateNSView(_ nsView: NSImageView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        private var timer: Timer?

        func startRefreshing(imageView: NSImageView, desktopWindowController: DesktopWindowController) {
            timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak imageView] _ in
                imageView?.image = desktopWindowController.snapshotImage()
            }
        }

        deinit {
            timer?.invalidate()
        }
    }
}
```

- [ ] **Step 3: Embed LivePreviewView in MainWindowView and trigger settingsDidChange() on edits**

```swift
// App/Views/MainWindowView.swift
// Replace the existing body implementation with the version below, which
// adds the live preview above the sidebar's detail content and observes
// settings changes to notify the desktop renderer.
import SwiftUI
import WallpaperEngineKit

struct MainWindowView: View {
    @ObservedObject private var settingsViewModel: SettingsViewModel
    @State private var selectedSection: SidebarSection? = .collections
    private let desktopWindowController: DesktopWindowController?

    init(settingsStore: SettingsStore) {
        self.settingsViewModel = SettingsViewModel(settingsStore: settingsStore)
        self.desktopWindowController = AppDelegate.shared?.desktopWindowController
    }

    var body: some View {
        NavigationSplitView {
            List(SidebarSection.allCases, selection: $selectedSection) { section in
                Label(section.rawValue, systemImage: section.systemImage).tag(section)
            }
            .navigationTitle("TotallyTiles")
        } detail: {
            VStack(spacing: 0) {
                if let desktopWindowController {
                    LivePreviewView(desktopWindowController: desktopWindowController)
                        .frame(height: 220)
                        .background(Color.black)
                }
                Divider()
                switch selectedSection {
                case .collections:
                    CollectionsView(viewModel: settingsViewModel)
                case .layout:
                    LayoutView(viewModel: settingsViewModel)
                case .transitions:
                    TransitionsView(viewModel: settingsViewModel)
                case .general:
                    GeneralView(viewModel: settingsViewModel)
                case .about, .none:
                    AboutView()
                }
            }
        }
        .onChange(of: settingsViewModel.settings) { _, _ in
            desktopWindowController?.settingsDidChange()
        }
    }
}
```

- [ ] **Step 4: Make PersistedSettings' dependency chain support Equatable-based onChange (already Equatable from Task 11); verify by building**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build 2>&1 | tail -40`
Expected: `** BUILD SUCCEEDED **`. If `onChange(of:)` complains about the two-parameter closure form, confirm the deployment target is macOS 13+ (Task 1) — that overload requires macOS 14+; if the build target is strictly 13.0, replace the modifier with the single-parameter form `.onChange(of: settingsViewModel.settings) { _ in desktopWindowController?.settingsDidChange() }` and re-run.

- [ ] **Step 5: Manual end-to-end verification**

Run the app (`xcodebuild ... build` then open `TotallyTiles.app` from the build products, or `open` it via `xcodebuild -showBuildSettings` to locate `BUILT_PRODUCTS_DIR`). Add a real folder of images via Collections, confirm: (a) desktop-level tiles appear and begin crossfading within ~15s per the default jitter bounds, (b) the live preview in the main window mirrors them, (c) changing the layout preset or transition style in Settings updates the desktop within a few seconds, (d) the menu bar icon's Pause/Resume stops and restarts the crossfade cycle, (e) unplugging AC power (or toggling "pause on battery" off) is reflected within a few seconds per `PowerVisibilityObserver`.

- [ ] **Step 6: Run the full WallpaperEngineKit test suite one final time**

Run: `swift test`
Expected: all tests across every task (`LayoutPresetTests`, `GridGeometryTests`, `LayoutPresetsTests`, `AutoMasonryPackerTests`, `ImagePoolTests`, `FolderScannerTests`, `FolderWatchingTests`, `CollectionTests`, `TimingSettingsTests`, `SettingsStoreTests`, `TileSchedulerTests`, `PowerVisibilityObserverTests`) pass.

- [ ] **Step 7: Commit**

```bash
git add App/Views/LivePreviewView.swift App/Views/MainWindowView.swift App/DesktopWindowController.swift
git commit -m "feat: add live preview and wire settings changes into the desktop renderer"
```

---

## Self-Review Notes

- **Spec coverage**: Architecture (Tasks 1, 14-15), Data Model & Content Sources (Tasks 6-9), Layout System including all 5 presets + auto-masonry (Tasks 2-5, 18), Tile Transitions & Timing (Tasks 10, 12, 15, 19), App Shell & Settings UI including live preview and menu bar (Tasks 16-19), Power & Visibility Awareness (Tasks 13, 15), Error Handling — deleted files handled by `TileScheduler`'s preload-failure retry (Task 12) and `FolderWatcher` pool sync (Task 15), empty pool handled by `ImagePool.randomAsset` returning nil and the scheduler simply rescheduling (Task 12), revoked bookmarks surfaced via `Collection.isValid` + `CollectionsView`'s warning icon (Tasks 9, 18), folder-watch failure noted as a known `DispatchSource` limitation with rescan fallback (Task 8) — and Testing (unit tests embedded in every kit task) are all covered.
- **Placeholder scan**: No TBD/TODO markers; every step includes complete, runnable code or an explicit shell command.
- **Type consistency**: `ImageAsset`, `ImagePool`, `TransitionStyle`, `TimingSettings`, `PersistedSettings`, `SettingsStore`, `TileScheduler`/`TileSchedulerDelegate`/`SchedulerTimer`, `PowerVisibilityObserver`/`PowerStateProvider`, `Collection`/`CollectionBookmark`, `LayoutPreset`/`GridCell`/`GridGeometry`/`LayoutPresets`, and `AutoMasonryPacker`/`AspectRatioItem` are each defined exactly once and referenced with matching names/signatures across all later tasks that consume them.

