# Vintage Prints Scene Mode Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the earlier (incorrect) per-tile "Vintage Prints" transition animator with a new top-level full-screen Wallpaper Mode that recreates macOS's actual Vintage Prints screen saver: a scattered pile of desaturated white-bordered photo prints with one full-color focal print doing a slow zoom/twist, periodically crossfading the whole scene to a fresh pile.

**Architecture:** A new `WallpaperMode` setting (`.masonryGrid` / `.vintagePrints`) branches `DesktopWindowController.rebuildWindows()` between the existing per-tile masonry grid and a new full-screen `VintagePrintsSceneView` (one per monitor, all mirroring an identical scene). Scene composition (which photos, where, how tilted) is pure, unit-tested logic in `WallpaperEngineKit`; a small `VintagePrintsSceneController` in the App target owns the scene-swap timer and image decoding and pushes identical scenes to every screen's view.

**Tech Stack:** Swift 5.9, AppKit, Core Animation (`CALayer`/`CATransaction`/`CABasicAnimation`), Core Image (`CIFilter` for desaturation), Swift Package Manager (`WallpaperEngineKit` library target + App target via `xcodegen`), XCTest.

## Global Constraints

- `TotallyTiles.xcodeproj` is gitignored; every App-target task must run `xcodegen generate &&` before `xcodebuild` (never commit the `.xcodeproj`).
- `swift test` covers only the `WallpaperEngineKit` package; App-target (CALayer/AppKit) code is verified via `xcodebuild ... build` success plus the final manual verification checklist — this mirrors the existing project convention (no CALayer unit tests exist anywhere in this codebase).
- New pure-logic files in `WallpaperEngineKit` follow the existing convention: plain `Double.random(in:)` / `Int.random(in:)` / `.shuffled()`, no injectable RNG, and bounds-check-style tests with 200-iteration loops (see `KenBurnsMathTests.swift`, `TimingSettingsTests.swift`).
- Placement/motion tuning values (background print count, tilt ranges, zoom ranges, crossfade duration) are fixed constants, not user-facing settings — the only new user-facing control is the Scene Duration slider, consistent with the project's established preference for fixed constants over proliferating sliders.
- Every commit's message and any doc changes follow the existing terse, present-tense `feat:`/`fix:`/`docs:`/`test:` style already used in this repo's history.

---

### Task 1: Remove the per-tile Vintage Prints transition system

**Files:**
- Delete: `App/Transitions/VintagePrintsAnimator.swift`
- Delete: `Sources/WallpaperEngineKit/Transitions/VintagePrintsMath.swift`
- Delete: `Tests/WallpaperEngineKitTests/Transitions/VintagePrintsMathTests.swift`
- Modify: `Sources/WallpaperEngineKit/Transitions/TransitionStyle.swift`
- Modify: `App/Transitions/TileTransitionAnimatorFactory.swift`
- Modify: `App/Views/TransitionsView.swift:12-21`
- Modify: `Tests/WallpaperEngineKitTests/Transitions/TimingSettingsTests.swift`

**Interfaces:**
- Produces: `TransitionStyle` with exactly 4 cases again (`crossfade`, `slide`, `kenBurns`, `blurDissolve`); no other task in this plan touches these files further.

- [ ] **Step 1: Delete the three per-tile Vintage Prints files**

```bash
git rm App/Transitions/VintagePrintsAnimator.swift
git rm Sources/WallpaperEngineKit/Transitions/VintagePrintsMath.swift
git rm Tests/WallpaperEngineKitTests/Transitions/VintagePrintsMathTests.swift
```

- [ ] **Step 2: Remove the `.vintagePrints` case from `TransitionStyle`**

Replace the full contents of `Sources/WallpaperEngineKit/Transitions/TransitionStyle.swift`:

```swift
import Foundation

/// Global transition applied on every tile swap.
public enum TransitionStyle: String, Codable, CaseIterable {
    case crossfade
    case slide
    case kenBurns
    case blurDissolve
}
```

- [ ] **Step 3: Remove the factory's `.vintagePrints` branch**

Replace the full contents of `App/Transitions/TileTransitionAnimatorFactory.swift`:

```swift
// App/Transitions/TileTransitionAnimatorFactory.swift
import WallpaperEngineKit

/// Resolves a `TransitionStyle` to its concrete `TileTransitionAnimator`.
/// This is the only place that needs to change when a new style is added.
enum TileTransitionAnimatorFactory {
    static func makeAnimator(for style: TransitionStyle) -> TileTransitionAnimator {
        switch style {
        case .crossfade:
            return CrossfadeAnimator()
        case .slide:
            return ShiftingTilesAnimator()
        case .kenBurns:
            return KenBurnsAnimator()
        case .blurDissolve:
            return BlurDissolveAnimator()
        }
    }
}
```

- [ ] **Step 4: Remove the "Vintage Prints" picker segment**

In `App/Views/TransitionsView.swift`, replace the `Picker` block (currently lines 12-21):

```swift
            Picker("Style", selection: Binding(
                get: { viewModel.settings.transitionStyle },
                set: { viewModel.setTransitionStyle($0) }
            )) {
                Text("Crossfade").tag(TransitionStyle.crossfade)
                Text("Shifting Tiles").tag(TransitionStyle.slide)
                Text("Zoom / Ken Burns").tag(TransitionStyle.kenBurns)
                Text("Blur Dissolve").tag(TransitionStyle.blurDissolve)
            }
            .pickerStyle(.segmented)
```

- [ ] **Step 5: Update the case-count test**

In `Tests/WallpaperEngineKitTests/Transitions/TimingSettingsTests.swift`, replace the `testTransitionStyleHasFiveCases` test:

```swift
    func testTransitionStyleHasFourCases() {
        XCTAssertEqual(TransitionStyle.allCases.count, 4)
        XCTAssertEqual(TransitionStyle.crossfade.rawValue, "crossfade")
        XCTAssertEqual(TransitionStyle.blurDissolve.rawValue, "blurDissolve")
    }
```

- [ ] **Step 6: Run the package test suite**

Run: `swift test`
Expected: all tests pass, 0 failures (42 tests: 46 minus the 4 deleted `VintagePrintsMathTests`).

- [ ] **Step 7: Verify the App target still builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 8: Commit**

```bash
git add -A
git commit -m "revert: remove per-tile Vintage Prints transition style

Superseded by a full-screen Vintage Prints wallpaper mode (see
docs/superpowers/specs/2026-08-07-vintage-prints-scene-design.md);
the per-tile version didn't match macOS's actual Vintage Prints
screen saver."
```

---

### Task 2: Add `WallpaperMode` and wire it into `PersistedSettings`

**Files:**
- Create: `Sources/WallpaperEngineKit/VintagePrints/WallpaperMode.swift`
- Modify: `Sources/WallpaperEngineKit/Settings/SettingsStore.swift`
- Test: `Tests/WallpaperEngineKitTests/Settings/SettingsStoreTests.swift`

**Interfaces:**
- Consumes: nothing new.
- Produces: `public enum WallpaperMode: String, Codable, CaseIterable { case masonryGrid, vintagePrints }`; `PersistedSettings.wallpaperMode: WallpaperMode` (default `.masonryGrid`).

- [ ] **Step 1: Write `WallpaperMode`**

```swift
// Sources/WallpaperEngineKit/VintagePrints/WallpaperMode.swift
import Foundation

/// The top-level rendering mode for the desktop wallpaper: the existing
/// per-tile masonry grid, or the full-screen Vintage Prints scattered-photo
/// scene.
public enum WallpaperMode: String, Codable, CaseIterable {
    case masonryGrid
    case vintagePrints
}
```

- [ ] **Step 2: Add `wallpaperMode` to `PersistedSettings`**

In `Sources/WallpaperEngineKit/Settings/SettingsStore.swift`, add the field and default value:

```swift
public struct PersistedSettings: Codable, Equatable {
    public var collections: [Collection]
    public var activeCollectionID: UUID?
    public var activeLayoutPresetID: String
    public var autoMasonryEnabled: Bool
    public var autoMasonryColumnCount: Int
    public var transitionStyle: TransitionStyle
    public var timing: TimingSettings
    public var wallpaperMode: WallpaperMode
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
        wallpaperMode: .masonryGrid,
        pauseOnBattery: true,
        pauseWhenNotVisible: true,
        launchAtLogin: false
    )
}
```

(This is a full replacement of the existing `PersistedSettings` struct body — insert the new `wallpaperMode` field and default in place, keeping every other field unchanged.)

- [ ] **Step 3: Add a round-trip test**

In `Tests/WallpaperEngineKitTests/Settings/SettingsStoreTests.swift`, add a new test:

```swift
    func testWallpaperModeDefaultsToMasonryGridAndRoundTrips() throws {
        let store = SettingsStore(fileURL: tempFileURL)
        XCTAssertEqual(store.settings.wallpaperMode, .masonryGrid)

        store.update { $0.wallpaperMode = .vintagePrints }
        try store.save()

        let reloadedStore = SettingsStore(fileURL: tempFileURL)
        XCTAssertEqual(reloadedStore.settings.wallpaperMode, .vintagePrints)
    }
```

- [ ] **Step 4: Run the package test suite**

Run: `swift test`
Expected: all tests pass, 0 failures (43 tests).

- [ ] **Step 5: Verify the App target still builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **` (nothing in the App target references `wallpaperMode` yet, so this only confirms no regression from the `PersistedSettings` change).

- [ ] **Step 6: Commit**

```bash
git add Sources/WallpaperEngineKit/VintagePrints/WallpaperMode.swift Sources/WallpaperEngineKit/Settings/SettingsStore.swift Tests/WallpaperEngineKitTests/Settings/SettingsStoreTests.swift
git commit -m "feat: add WallpaperMode setting (Masonry Grid / Vintage Prints)"
```

---

### Task 3: Add `VintagePrintsSettings` (the Scene Duration control)

**Files:**
- Create: `Sources/WallpaperEngineKit/VintagePrints/VintagePrintsSettings.swift`
- Test: `Tests/WallpaperEngineKitTests/VintagePrints/VintagePrintsSettingsTests.swift`
- Modify: `Sources/WallpaperEngineKit/Settings/SettingsStore.swift`
- Modify: `Tests/WallpaperEngineKitTests/Settings/SettingsStoreTests.swift`

**Interfaces:**
- Consumes: nothing new.
- Produces: `public struct VintagePrintsSettings: Codable, Equatable { public var sceneDurationSeconds: Double }`, `.default` (15.0 seconds); `PersistedSettings.vintagePrints: VintagePrintsSettings`.

- [ ] **Step 1: Write `VintagePrintsSettings`**

```swift
// Sources/WallpaperEngineKit/VintagePrints/VintagePrintsSettings.swift
import Foundation

/// User-configurable timing for Vintage Prints wallpaper mode. Every other
/// tuning value (print counts, tilt ranges, zoom range, crossfade duration)
/// is a fixed constant in `VintagePrintsSceneComposer`/the App target's
/// scene rendering code, not user-facing.
public struct VintagePrintsSettings: Codable, Equatable {
    /// How long one scene (a pile of prints + its focal photo) stays on
    /// screen before the whole scene crossfades to a fresh pile.
    public var sceneDurationSeconds: Double

    public init(sceneDurationSeconds: Double) {
        self.sceneDurationSeconds = sceneDurationSeconds
    }

    public static let `default` = VintagePrintsSettings(sceneDurationSeconds: 15.0)
}
```

- [ ] **Step 2: Write the default-value test**

```swift
// Tests/WallpaperEngineKitTests/VintagePrints/VintagePrintsSettingsTests.swift
import XCTest
@testable import WallpaperEngineKit

final class VintagePrintsSettingsTests: XCTestCase {
    func testDefaultSceneDuration() {
        XCTAssertEqual(VintagePrintsSettings.default.sceneDurationSeconds, 15.0, accuracy: 0.01)
    }
}
```

- [ ] **Step 3: Run the test to verify it passes**

Run: `swift test --filter VintagePrintsSettingsTests`
Expected: PASS (1 test).

- [ ] **Step 4: Add `vintagePrints` to `PersistedSettings`**

In `Sources/WallpaperEngineKit/Settings/SettingsStore.swift`, add the field and default (alongside the `wallpaperMode` field added in Task 2):

```swift
public struct PersistedSettings: Codable, Equatable {
    public var collections: [Collection]
    public var activeCollectionID: UUID?
    public var activeLayoutPresetID: String
    public var autoMasonryEnabled: Bool
    public var autoMasonryColumnCount: Int
    public var transitionStyle: TransitionStyle
    public var timing: TimingSettings
    public var wallpaperMode: WallpaperMode
    public var vintagePrints: VintagePrintsSettings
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
        wallpaperMode: .masonryGrid,
        vintagePrints: .default,
        pauseOnBattery: true,
        pauseWhenNotVisible: true,
        launchAtLogin: false
    )
}
```

- [ ] **Step 5: Add a round-trip test**

In `Tests/WallpaperEngineKitTests/Settings/SettingsStoreTests.swift`, add:

```swift
    func testVintagePrintsSettingsDefaultsAndRoundTrips() throws {
        let store = SettingsStore(fileURL: tempFileURL)
        XCTAssertEqual(store.settings.vintagePrints, VintagePrintsSettings.default)

        store.update { $0.vintagePrints.sceneDurationSeconds = 30.0 }
        try store.save()

        let reloadedStore = SettingsStore(fileURL: tempFileURL)
        XCTAssertEqual(reloadedStore.settings.vintagePrints.sceneDurationSeconds, 30.0, accuracy: 0.01)
    }
```

- [ ] **Step 6: Run the package test suite**

Run: `swift test`
Expected: all tests pass, 0 failures (45 tests).

- [ ] **Step 7: Verify the App target still builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 8: Commit**

```bash
git add Sources/WallpaperEngineKit/VintagePrints/VintagePrintsSettings.swift Tests/WallpaperEngineKitTests/VintagePrints/VintagePrintsSettingsTests.swift Sources/WallpaperEngineKit/Settings/SettingsStore.swift Tests/WallpaperEngineKitTests/Settings/SettingsStoreTests.swift
git commit -m "feat: add VintagePrintsSettings (scene duration control)"
```

---

### Task 4: `VintagePrintsScene` value types

**Files:**
- Create: `Sources/WallpaperEngineKit/VintagePrints/VintagePrintsScene.swift`

**Interfaces:**
- Consumes: nothing new.
- Produces: `public struct PrintPlacement: Equatable` (fields: `centerXFraction`, `centerYFraction`, `widthFraction`, `rotationDegrees`: all `Double`; `isFocal: Bool`); `public struct VintagePrintsScene: Equatable` (fields: `prints: [PrintPlacement]`, `assetURLs: [URL]`, same count/order — background prints first, exactly one focal print last).

This task has no test of its own (plain data types with no logic); Task 5's composer tests exercise it.

- [ ] **Step 1: Write the value types**

```swift
// Sources/WallpaperEngineKit/VintagePrints/VintagePrintsScene.swift
import Foundation

/// One print's position/size/tilt within a Vintage Prints scene, expressed
/// as fractions of the screen (0...1, origin top-left) so the same scene
/// renders identically regardless of monitor resolution.
public struct PrintPlacement: Equatable {
    public let centerXFraction: Double
    public let centerYFraction: Double
    public let widthFraction: Double
    public let rotationDegrees: Double
    /// Exactly one print per scene has `isFocal == true`: the full-color
    /// print on top that continuously zooms/twists. All others are
    /// desaturated, static background prints.
    public let isFocal: Bool

    public init(centerXFraction: Double, centerYFraction: Double, widthFraction: Double, rotationDegrees: Double, isFocal: Bool) {
        self.centerXFraction = centerXFraction
        self.centerYFraction = centerYFraction
        self.widthFraction = widthFraction
        self.rotationDegrees = rotationDegrees
        self.isFocal = isFocal
    }
}

/// One full scattered pile of prints: background prints first, followed by
/// exactly one focal print (so renderers can add sublayers in this order and
/// have the focal print naturally end up on top). `assetURLs` is a parallel
/// array to `prints` -- same count and order.
public struct VintagePrintsScene: Equatable {
    public let prints: [PrintPlacement]
    public let assetURLs: [URL]

    public init(prints: [PrintPlacement], assetURLs: [URL]) {
        self.prints = prints
        self.assetURLs = assetURLs
    }
}
```

- [ ] **Step 2: Verify the package still builds**

Run: `swift build`
Expected: builds with no errors (new file compiles; nothing references it yet).

- [ ] **Step 3: Commit**

```bash
git add Sources/WallpaperEngineKit/VintagePrints/VintagePrintsScene.swift
git commit -m "feat: add VintagePrintsScene and PrintPlacement value types"
```

---

### Task 5: `VintagePrintsSceneComposer` (scene composition + focal motion, pure logic)

**Files:**
- Create: `Sources/WallpaperEngineKit/VintagePrints/VintagePrintsSceneComposer.swift`
- Test: `Tests/WallpaperEngineKitTests/VintagePrints/VintagePrintsSceneComposerTests.swift`

**Interfaces:**
- Consumes: `PrintPlacement`, `VintagePrintsScene` (Task 4).
- Produces: `public enum VintagePrintsSceneComposer` with `static func makeScene(assetPool: [URL]) -> VintagePrintsScene`; `public struct FocalMotionKeyframe: Equatable { public let endScale: CGFloat; public let rotationDriftDegrees: Double }`; `static func randomFocalMotion() -> FocalMotionKeyframe`. Consumed by Task 6 (`VintagePrintsSceneView`) and Task 7 (`VintagePrintsSceneController`).

- [ ] **Step 1: Write the failing tests**

```swift
// Tests/WallpaperEngineKitTests/VintagePrints/VintagePrintsSceneComposerTests.swift
import XCTest
@testable import WallpaperEngineKit

final class VintagePrintsSceneComposerTests: XCTestCase {
    func testMakeSceneReturnsEmptySceneWhenFewerThanTwoAssets() {
        XCTAssertEqual(VintagePrintsSceneComposer.makeScene(assetPool: []), VintagePrintsScene(prints: [], assetURLs: []))
        let one = [URL(fileURLWithPath: "/tmp/a.jpg")]
        XCTAssertEqual(VintagePrintsSceneComposer.makeScene(assetPool: one), VintagePrintsScene(prints: [], assetURLs: []))
    }

    func testMakeSceneHasExactlyOneFocalPrintLast() {
        let pool = (0..<12).map { URL(fileURLWithPath: "/tmp/\($0).jpg") }
        for _ in 0..<200 {
            let scene = VintagePrintsSceneComposer.makeScene(assetPool: pool)
            XCTAssertEqual(scene.prints.last?.isFocal, true)
            XCTAssertEqual(scene.prints.dropLast().filter(\.isFocal).count, 0)
            XCTAssertEqual(scene.prints.count, scene.assetURLs.count)
        }
    }

    func testMakeSceneBackgroundCountWithinRange() {
        let pool = (0..<20).map { URL(fileURLWithPath: "/tmp/\($0).jpg") }
        for _ in 0..<200 {
            let scene = VintagePrintsSceneComposer.makeScene(assetPool: pool)
            let backgroundCount = scene.prints.count - 1
            XCTAssertTrue(VintagePrintsSceneComposer.backgroundCountRange.contains(backgroundCount))
        }
    }

    func testMakeSceneCapsBackgroundCountToAvailablePool() {
        // Only 3 assets available: at most 2 can be background (leaving 1 for focal).
        let pool = (0..<3).map { URL(fileURLWithPath: "/tmp/\($0).jpg") }
        for _ in 0..<200 {
            let scene = VintagePrintsSceneComposer.makeScene(assetPool: pool)
            XCTAssertLessThanOrEqual(scene.prints.count - 1, 2)
            XCTAssertGreaterThanOrEqual(scene.prints.count, 2)
        }
    }

    func testMakeSceneUsesDistinctURLsWhenPoolIsLargeEnough() {
        let pool = (0..<20).map { URL(fileURLWithPath: "/tmp/\($0).jpg") }
        for _ in 0..<200 {
            let scene = VintagePrintsSceneComposer.makeScene(assetPool: pool)
            XCTAssertEqual(Set(scene.assetURLs).count, scene.assetURLs.count)
        }
    }

    func testBackgroundPlacementsStayWithinConfiguredRanges() {
        let pool = (0..<20).map { URL(fileURLWithPath: "/tmp/\($0).jpg") }
        for _ in 0..<200 {
            let scene = VintagePrintsSceneComposer.makeScene(assetPool: pool)
            for placement in scene.prints.dropLast() {
                XCTAssertTrue(VintagePrintsSceneComposer.backgroundCenterRange.contains(placement.centerXFraction))
                XCTAssertTrue(VintagePrintsSceneComposer.backgroundCenterRange.contains(placement.centerYFraction))
                XCTAssertTrue(VintagePrintsSceneComposer.backgroundWidthFractionRange.contains(placement.widthFraction))
                XCTAssertTrue(VintagePrintsSceneComposer.backgroundRotationRangeDegrees.contains(placement.rotationDegrees))
            }
        }
    }

    func testFocalPlacementStaysWithinConfiguredRanges() {
        let pool = (0..<20).map { URL(fileURLWithPath: "/tmp/\($0).jpg") }
        for _ in 0..<200 {
            let scene = VintagePrintsSceneComposer.makeScene(assetPool: pool)
            guard let focal = scene.prints.last else { XCTFail("expected a focal print"); continue }
            XCTAssertTrue(VintagePrintsSceneComposer.focalCenterRange.contains(focal.centerXFraction))
            XCTAssertTrue(VintagePrintsSceneComposer.focalCenterRange.contains(focal.centerYFraction))
            XCTAssertTrue(VintagePrintsSceneComposer.focalWidthFractionRange.contains(focal.widthFraction))
            XCTAssertTrue(VintagePrintsSceneComposer.focalRotationRangeDegrees.contains(focal.rotationDegrees))
        }
    }

    func testRandomFocalMotionStaysWithinConfiguredRanges() {
        for _ in 0..<200 {
            let motion = VintagePrintsSceneComposer.randomFocalMotion()
            XCTAssertTrue(VintagePrintsSceneComposer.focalEndScaleRange.contains(motion.endScale))
            XCTAssertTrue(VintagePrintsSceneComposer.focalRotationDriftRangeDegrees.contains(motion.rotationDriftDegrees))
        }
    }
}
```

- [ ] **Step 2: Run the tests to verify they fail**

Run: `swift test --filter VintagePrintsSceneComposerTests`
Expected: FAIL with "cannot find 'VintagePrintsSceneComposer' in scope".

- [ ] **Step 3: Write `VintagePrintsSceneComposer`**

```swift
// Sources/WallpaperEngineKit/VintagePrints/VintagePrintsSceneComposer.swift
import Foundation
import CoreGraphics

/// Pure logic for composing one Vintage Prints scene: which photos to use
/// and where to scatter them, plus the focal print's zoom/twist motion. No
/// AppKit/CALayer dependency, fully unit testable. All ranges here are
/// fixed constants (not user-facing settings) per the design spec.
public enum VintagePrintsSceneComposer {
    public static let backgroundCountRange: ClosedRange<Int> = 5...8
    /// Allows slight off-edge bleed, like a spilled pile of prints.
    public static let backgroundCenterRange: ClosedRange<Double> = -0.05...1.05
    public static let backgroundWidthFractionRange: ClosedRange<Double> = 0.16...0.26
    public static let backgroundRotationRangeDegrees: ClosedRange<Double> = -15...15

    public static let focalCenterRange: ClosedRange<Double> = 0.35...0.65
    public static let focalWidthFractionRange: ClosedRange<Double> = 0.30...0.42
    public static let focalRotationRangeDegrees: ClosedRange<Double> = -6...6

    public static let focalEndScaleRange: ClosedRange<CGFloat> = 1.04...1.12
    public static let focalRotationDriftRangeDegrees: ClosedRange<Double> = -4...4

    /// Composes one scene from `assetPool` (every currently-available photo
    /// URL). Picks a random number of distinct background photos (capped to
    /// what the pool can support) plus one more distinct photo for the
    /// focal print. Returns an empty scene if `assetPool` has fewer than 2
    /// photos (not enough for a background print + a focal print).
    public static func makeScene(assetPool: [URL]) -> VintagePrintsScene {
        guard assetPool.count >= 2 else {
            return VintagePrintsScene(prints: [], assetURLs: [])
        }

        let backgroundCount = min(Int.random(in: backgroundCountRange), assetPool.count - 1)
        let shuffled = assetPool.shuffled()
        let backgroundURLs = Array(shuffled.prefix(backgroundCount))
        let focalURL = shuffled[backgroundCount]

        var prints: [PrintPlacement] = backgroundURLs.map { _ in
            PrintPlacement(
                centerXFraction: Double.random(in: backgroundCenterRange),
                centerYFraction: Double.random(in: backgroundCenterRange),
                widthFraction: Double.random(in: backgroundWidthFractionRange),
                rotationDegrees: Double.random(in: backgroundRotationRangeDegrees),
                isFocal: false
            )
        }
        prints.append(PrintPlacement(
            centerXFraction: Double.random(in: focalCenterRange),
            centerYFraction: Double.random(in: focalCenterRange),
            widthFraction: Double.random(in: focalWidthFractionRange),
            rotationDegrees: Double.random(in: focalRotationRangeDegrees),
            isFocal: true
        ))

        return VintagePrintsScene(prints: prints, assetURLs: backgroundURLs + [focalURL])
    }

    public struct FocalMotionKeyframe: Equatable {
        /// The focal print's photo layer scales from 1.0 up to this value
        /// over the scene's dwell time.
        public let endScale: CGFloat
        /// Added to the focal print's static `rotationDegrees` over the same
        /// duration, for a subtle continuous "twist".
        public let rotationDriftDegrees: Double
    }

    /// A random zoom/twist keyframe for the focal print's continuous idle
    /// animation while its scene is on screen.
    public static func randomFocalMotion() -> FocalMotionKeyframe {
        FocalMotionKeyframe(
            endScale: CGFloat.random(in: focalEndScaleRange),
            rotationDriftDegrees: Double.random(in: focalRotationDriftRangeDegrees)
        )
    }
}
```

- [ ] **Step 4: Run the tests to verify they pass**

Run: `swift test --filter VintagePrintsSceneComposerTests`
Expected: PASS (8 tests).

- [ ] **Step 5: Run the full package test suite**

Run: `swift test`
Expected: all tests pass, 0 failures (53 tests: 45 + 8 new).

- [ ] **Step 6: Commit**

```bash
git add Sources/WallpaperEngineKit/VintagePrints/VintagePrintsSceneComposer.swift Tests/WallpaperEngineKitTests/VintagePrints/VintagePrintsSceneComposerTests.swift
git commit -m "feat: add VintagePrintsSceneComposer (scene layout + focal motion)"
```

---

### Task 6: `VintagePrintsSceneView` (App target rendering + crossfade + pause/resume)

**Files:**
- Create: `App/VintagePrints/VintagePrintsSceneView.swift`

**Interfaces:**
- Consumes: `VintagePrintsScene`, `PrintPlacement` (Task 4); `VintagePrintsSceneComposer.randomFocalMotion()`, `FocalMotionKeyframe` (Task 5).
- Produces: `final class VintagePrintsSceneView: NSView` with `func showScene(_ scene: VintagePrintsScene, images: [CGImage], transitionDuration: TimeInterval, focalAnimationDuration: TimeInterval)` and `func setPaused(_ paused: Bool)`. Consumed by Task 7 (`VintagePrintsSceneController`) and Task 8 (`DesktopWindowController`).

This is purely additive App-target code; nothing else references `VintagePrintsSceneView` until Task 7, so this task's only verification is a successful build.

- [ ] **Step 1: Write `VintagePrintsSceneView`**

```swift
// App/VintagePrints/VintagePrintsSceneView.swift
import AppKit
import CoreImage
import WallpaperEngineKit

/// Full-screen view for Vintage Prints wallpaper mode. Renders a scattered
/// pile of desaturated white-bordered photo prints plus one full-color
/// focal print that continuously zooms/twists. `showScene` crossfades the
/// whole pile to a fresh one every time it's called.
final class VintagePrintsSceneView: NSView {
    /// Marks the focal print's CALayer within a scene container so
    /// pause/resume can find it without relying on sublayer ordering.
    private static let focalLayerName = "vintagePrintsFocalPrint"
    private static let focalAnimationKey = "vintagePrintsFocalIdle"
    private static let printBorderInsetFraction: CGFloat = 0.06

    private var currentContainer: CALayer?
    private var nextContainer: CALayer?
    private var isPaused = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.black.cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Renders `scene` into a fresh container layer (with `images`, a
    /// parallel array to `scene.prints`/`scene.assetURLs` already decoded by
    /// the caller off the main thread) and crossfades to it from whatever's
    /// currently showing. `focalAnimationDuration` is how long the focal
    /// print's zoom/twist should take to reach its end keyframe -- callers
    /// pass the configured scene duration so the motion spans the whole
    /// dwell time.
    func showScene(_ scene: VintagePrintsScene, images: [CGImage], transitionDuration: TimeInterval, focalAnimationDuration: TimeInterval) {
        guard let rootLayer = layer, images.count == scene.prints.count else { return }

        let container = makeContainer(for: scene, images: images, focalAnimationDuration: focalAnimationDuration)
        container.opacity = 0
        rootLayer.addSublayer(container)
        nextContainer = container
        if isPaused {
            setFocalAnimationPaused(true, in: container)
        }

        let previousContainer = currentContainer
        CATransaction.begin()
        CATransaction.setAnimationDuration(transitionDuration)
        CATransaction.setCompletionBlock { [weak self] in
            previousContainer?.removeFromSuperlayer()
            self?.currentContainer = container
            self?.nextContainer = nil
        }
        container.opacity = 1
        previousContainer?.opacity = 0
        CATransaction.commit()
    }

    /// Freezes or resumes the focal print's zoom/twist animation in every
    /// live scene container (both the currently-showing one and, if a
    /// crossfade is mid-flight, the incoming one), mirroring the
    /// speed/timeOffset freeze technique `KenBurnsAnimator` uses.
    func setPaused(_ paused: Bool) {
        isPaused = paused
        [currentContainer, nextContainer].compactMap { $0 }.forEach {
            setFocalAnimationPaused(paused, in: $0)
        }
    }

    private func setFocalAnimationPaused(_ paused: Bool, in container: CALayer) {
        guard let focalLayer = container.sublayers?.first(where: { $0.name == Self.focalLayerName }) else { return }
        if paused {
            guard focalLayer.speed != 0 else { return }
            let pausedTime = focalLayer.convertTime(CACurrentMediaTime(), from: nil)
            focalLayer.speed = 0
            focalLayer.timeOffset = pausedTime
        } else {
            guard focalLayer.speed == 0 else { return }
            let pausedTime = focalLayer.timeOffset
            focalLayer.speed = 1
            focalLayer.timeOffset = 0
            focalLayer.beginTime = 0
            let timeSincePause = focalLayer.convertTime(CACurrentMediaTime(), from: nil) - pausedTime
            focalLayer.beginTime = timeSincePause
        }
    }

    private func makeContainer(for scene: VintagePrintsScene, images: [CGImage], focalAnimationDuration: TimeInterval) -> CALayer {
        let container = CALayer()
        container.frame = bounds
        for (index, placement) in scene.prints.enumerated() {
            let printLayer = makePrintLayer(placement: placement, image: images[index], containerSize: bounds.size)
            container.addSublayer(printLayer)
            if placement.isFocal {
                printLayer.name = Self.focalLayerName
                beginFocalAnimation(on: printLayer, baseRotationDegrees: placement.rotationDegrees, duration: focalAnimationDuration)
            } else {
                printLayer.setAffineTransform(CGAffineTransform(rotationAngle: CGFloat(placement.rotationDegrees * .pi / 180)))
            }
        }
        return container
    }

    /// Builds one white-bordered "print": a white background layer sized to
    /// `placement`, with the photo inset inside it (desaturated for
    /// background prints, full color for the focal one).
    private func makePrintLayer(placement: PrintPlacement, image: CGImage, containerSize: CGSize) -> CALayer {
        let width = containerSize.width * CGFloat(placement.widthFraction)
        let aspect = CGFloat(image.height) / CGFloat(image.width)
        let height = width * aspect
        let centerX = containerSize.width * CGFloat(placement.centerXFraction)
        // placement's Y fraction is top-down (0 = top of screen); CALayer
        // geometry here uses AppKit's bottom-left origin, so flip it.
        let centerY = containerSize.height - containerSize.height * CGFloat(placement.centerYFraction)

        let borderLayer = CALayer()
        borderLayer.backgroundColor = NSColor.white.cgColor
        borderLayer.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        borderLayer.position = CGPoint(x: centerX, y: centerY)
        borderLayer.shadowColor = NSColor.black.cgColor
        borderLayer.shadowOpacity = 0.35
        borderLayer.shadowRadius = 6
        borderLayer.shadowOffset = CGSize(width: 0, height: -3)

        let inset = min(width, height) * Self.printBorderInsetFraction
        let photoLayer = CALayer()
        photoLayer.contents = image
        photoLayer.contentsGravity = .resizeAspectFill
        photoLayer.frame = borderLayer.bounds.insetBy(dx: inset, dy: inset)
        photoLayer.masksToBounds = true
        if !placement.isFocal {
            photoLayer.filters = [CIFilter(name: "CIPhotoEffectMono")].compactMap { $0 }
        }
        borderLayer.addSublayer(photoLayer)

        return borderLayer
    }

    /// Starts the focal print's continuous zoom/twist: scale grows from 1.0
    /// to a random end scale, rotation drifts from its static placement
    /// tilt by a small random delta, both over `duration`.
    private func beginFocalAnimation(on printLayer: CALayer, baseRotationDegrees: Double, duration: TimeInterval) {
        let motion = VintagePrintsSceneComposer.randomFocalMotion()
        func transform(scale: CGFloat, rotationDegrees: Double) -> CATransform3D {
            let rotation = CATransform3DMakeRotation(CGFloat(rotationDegrees * .pi / 180), 0, 0, 1)
            let scaling = CATransform3DMakeScale(scale, scale, 1)
            return CATransform3DConcat(scaling, rotation)
        }
        let startTransform = transform(scale: 1.0, rotationDegrees: baseRotationDegrees)
        let endTransform = transform(scale: motion.endScale, rotationDegrees: baseRotationDegrees + motion.rotationDriftDegrees)

        printLayer.transform = startTransform
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = NSValue(caTransform3D: startTransform)
        animation.toValue = NSValue(caTransform3D: endTransform)
        animation.duration = duration
        animation.fillMode = .forwards
        animation.isRemovedOnCompletion = false
        printLayer.add(animation, forKey: Self.focalAnimationKey)
    }
}
```

- [ ] **Step 2: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`. `App/VintagePrints/` is already covered by `project.yml`'s `sources: path: App` glob — no `project.yml` change needed.

- [ ] **Step 3: Commit**

```bash
git add App/VintagePrints/VintagePrintsSceneView.swift
git commit -m "feat: add VintagePrintsSceneView (scattered-pile rendering + crossfade)"
```

---

### Task 7: `VintagePrintsSceneController` (scene-swap timer + image decoding)

**Files:**
- Create: `App/VintagePrints/VintagePrintsSceneController.swift`

**Interfaces:**
- Consumes: `ImagePool`, `ImageAsset` (`WallpaperEngineKit`, existing); `VintagePrintsSettings` (Task 3); `VintagePrintsSceneComposer.makeScene(assetPool:)`, `VintagePrintsScene` (Task 4/5); `VintagePrintsSceneView.showScene(...)`, `.setPaused(_:)` (Task 6).
- Produces: `final class VintagePrintsSceneController` with `init(pool: ImagePool, settings: VintagePrintsSettings)`, `func start(sceneViews: [VintagePrintsSceneView])`, `func stop()`, `func updateSettings(_ settings: VintagePrintsSettings)`, `func setPaused(_ paused: Bool)`. Consumed by Task 8 (`DesktopWindowController`).

This is purely additive App-target code; nothing else references it until Task 8, so this task's only verification is a successful build.

- [ ] **Step 1: Write `VintagePrintsSceneController`**

```swift
// App/VintagePrints/VintagePrintsSceneController.swift
import AppKit
import WallpaperEngineKit

/// Owns the scene-swap timer and image decoding for Vintage Prints mode,
/// composing one `VintagePrintsScene` at a time and pushing it identically
/// to every screen's `VintagePrintsSceneView` so all monitors mirror the
/// same pile of prints.
final class VintagePrintsSceneController {
    /// Fixed crossfade duration between one scene and the next -- not
    /// user-facing, per the design spec's "fixed constants over sliders"
    /// preference.
    private static let sceneCrossfadeDuration: TimeInterval = 1.5

    private let pool: ImagePool
    private var settings: VintagePrintsSettings
    private var sceneViews: [VintagePrintsSceneView] = []
    private var timer: Timer?
    private var isPaused = false

    init(pool: ImagePool, settings: VintagePrintsSettings) {
        self.pool = pool
        self.settings = settings
    }

    func start(sceneViews: [VintagePrintsSceneView]) {
        self.sceneViews = sceneViews
        showNextScene()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        sceneViews = []
    }

    func updateSettings(_ settings: VintagePrintsSettings) {
        self.settings = settings
    }

    /// Freezes/resumes every screen's focal-print animation and the scene
    /// timer itself, mirroring `DesktopWindowController.setPaused(_:)`'s
    /// existing masonry-mode pause behavior.
    func setPaused(_ paused: Bool) {
        isPaused = paused
        if paused {
            timer?.invalidate()
            timer = nil
        } else if !sceneViews.isEmpty {
            scheduleTimer()
        }
        sceneViews.forEach { $0.setPaused(paused) }
    }

    private func scheduleTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: settings.sceneDurationSeconds, repeats: false) { [weak self] _ in
            self?.showNextScene()
        }
    }

    private func showNextScene() {
        let assetURLs = pool.assets.map(\.url)
        let scene = VintagePrintsSceneComposer.makeScene(assetPool: assetURLs)
        guard !scene.prints.isEmpty else {
            // Not enough photos in the pool yet (e.g. collection still
            // loading); try again next cycle rather than showing nothing
            // forever.
            if !isPaused { scheduleTimer() }
            return
        }

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let decoded: [CGImage?] = scene.assetURLs.map { url in
                NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                let images = decoded.compactMap { $0 }
                guard images.count == decoded.count else {
                    // A file failed to decode (e.g. deleted mid-scan); skip
                    // this scene rather than showing a partially-broken
                    // pile, and try again next cycle.
                    if !self.isPaused { self.scheduleTimer() }
                    return
                }
                for sceneView in self.sceneViews {
                    sceneView.showScene(
                        scene,
                        images: images,
                        transitionDuration: Self.sceneCrossfadeDuration,
                        focalAnimationDuration: self.settings.sceneDurationSeconds
                    )
                }
                if !self.isPaused { self.scheduleTimer() }
            }
        }
    }
}
```

- [ ] **Step 2: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add App/VintagePrints/VintagePrintsSceneController.swift
git commit -m "feat: add VintagePrintsSceneController (scene timer + image decode)"
```

---

### Task 8: Wire Vintage Prints mode into `DesktopWindowController`

**Files:**
- Modify: `App/DesktopWindowController.swift`

**Interfaces:**
- Consumes: `WallpaperMode` (Task 2); `VintagePrintsSceneController` (Task 7), `VintagePrintsSceneView` (Task 6).
- Produces: no new public API; `rebuildWindows()`, `setPaused(_:)`, and `settingsDidChange()` all branch on `settingsStore.settings.wallpaperMode`.

- [ ] **Step 1: Add a `VintagePrintsSceneController` property**

Add alongside the other stored properties near the top of the class:

```swift
    private lazy var vintagePrintsController = VintagePrintsSceneController(
        pool: pool,
        settings: settingsStore.settings.vintagePrints
    )
```

- [ ] **Step 2: Branch `rebuildWindows()` on `wallpaperMode`**

Replace the full contents of `rebuildWindows()`:

```swift
    /// Tears down existing desktop windows and creates one borderless,
    /// click-through window per connected screen. In Masonry Grid mode each
    /// window hosts an identical mirrored set of TileViews positioned via
    /// the active layout preset; in Vintage Prints mode each window instead
    /// hosts one full-screen VintagePrintsSceneView, all driven by a single
    /// shared VintagePrintsSceneController so every screen mirrors the same
    /// scene.
    func rebuildWindows() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        tileViewsByWindow.removeAll()
        vintagePrintsController.stop()

        func makeWindow(for screen: NSScreen) -> NSWindow {
            let window = NSWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            // AppKit's NSWindow(contentRect:screen:) initializer miscalculates
            // the window's origin when the passed-in `screen` is a non-main
            // display whose backingScaleFactor differs from the main screen's
            // (e.g. a 1x external monitor alongside a 2x built-in Retina
            // display): the resulting window.frame.origin comes out scaled
            // incorrectly (observed doubled) even though contentRect was
            // already correct in that screen's own global points. Explicitly
            // re-asserting the frame after init works around this and is the
            // standard fix for this well-known AppKit quirk.
            window.setFrame(screen.frame, display: false)
            window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
            window.ignoresMouseEvents = true
            window.collectionBehavior = [.canJoinAllSpaces, .stationary]
            window.backgroundColor = .black
            window.isOpaque = true
            return window
        }

        switch settingsStore.settings.wallpaperMode {
        case .masonryGrid:
            let preset = LayoutPresets.all.first { $0.id == settingsStore.settings.activeLayoutPresetID }
                ?? LayoutPresets.classicMasonry

            for screen in NSScreen.screens {
                let window = makeWindow(for: screen)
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

        case .vintagePrints:
            var sceneViews: [VintagePrintsSceneView] = []
            for screen in NSScreen.screens {
                let window = makeWindow(for: screen)
                let sceneView = VintagePrintsSceneView(frame: NSRect(origin: .zero, size: screen.frame.size))
                window.contentView = sceneView
                window.orderFrontRegardless()

                windows.append(window)
                sceneViews.append(sceneView)
            }
            vintagePrintsController.updateSettings(settingsStore.settings.vintagePrints)
            vintagePrintsController.start(sceneViews: sceneViews)
        }
    }
```

- [ ] **Step 3: Branch `setPaused(_:)` on `wallpaperMode`**

Replace the full contents of `setPaused(_:)`:

```swift
    func setPaused(_ paused: Bool) {
        switch settingsStore.settings.wallpaperMode {
        case .masonryGrid:
            if paused {
                scheduler?.stop()
            } else {
                startScheduler()
            }
            for tileViews in tileViewsByWindow {
                for tileView in tileViews.values {
                    tileView.setIdleAnimationPaused(paused)
                }
            }
        case .vintagePrints:
            vintagePrintsController.setPaused(paused)
        }
    }
```

- [ ] **Step 4: Branch `settingsDidChange()` on `wallpaperMode`**

Replace the full contents of `settingsDidChange()`:

```swift
    /// Called by MainWindowView whenever settings change so layout/transition/
    /// timing/collection/power-saving/wallpaper-mode edits apply immediately
    /// rather than only on next launch.
    func settingsDidChange() {
        if settingsStore.settings.activeCollectionID != loadedCollectionID {
            loadActiveCollectionIntoPool()
        }

        switch settingsStore.settings.wallpaperMode {
        case .masonryGrid:
            let activeTileIDs = tileViewsByWindow.first.map { Array($0.keys) } ?? []
            let currentPresetStillApplies = !tileViewsByWindow.isEmpty && activeTileIDs.count == GridGeometry.resolve(
                preset: LayoutPresets.all.first { $0.id == settingsStore.settings.activeLayoutPresetID } ?? LayoutPresets.classicMasonry,
                screenSize: windows.first?.frame.size ?? .zero
            ).count
            if !currentPresetStillApplies {
                rebuildWindows()
                startScheduler()
            }
            scheduler?.updateTiming(settingsStore.settings.timing)
        case .vintagePrints:
            if tileViewsByWindow.isEmpty == false || windows.isEmpty {
                // Was in Masonry Grid mode (or has no windows yet); rebuild
                // into the Vintage Prints scene windows.
                rebuildWindows()
            }
            vintagePrintsController.updateSettings(settingsStore.settings.vintagePrints)
        }

        powerVisibilityObserver.updateSettings(
            pauseOnBattery: settingsStore.settings.pauseOnBattery,
            pauseWhenNotVisible: settingsStore.settings.pauseWhenNotVisible
        )
    }
```

Note: `tileViewsByWindow.isEmpty == false` is how this detects "we were previously in Masonry Grid mode" (masonry mode always populates `tileViewsByWindow`; Vintage Prints mode never does, since `rebuildWindows()`'s `.vintagePrints` branch doesn't touch `tileViewsByWindow`).

- [ ] **Step 5: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 6: Run the package test suite as a regression check**

Run: `swift test`
Expected: all tests pass, 0 failures (53 tests -- this task only touches the App target, so no new/changed WallpaperEngineKit tests).

- [ ] **Step 7: Commit**

```bash
git add App/DesktopWindowController.swift
git commit -m "feat: wire Vintage Prints mode into DesktopWindowController"
```

---

### Task 9: Settings UI — Wallpaper Mode picker + Scene Duration slider

**Files:**
- Modify: `App/Views/SettingsViewModel.swift`
- Modify: `App/Views/LayoutView.swift`

**Interfaces:**
- Consumes: `WallpaperMode` (Task 2), `VintagePrintsSettings` (Task 3).
- Produces: `SettingsViewModel.setWallpaperMode(_:)`, `SettingsViewModel.setVintagePrintsSettings(_:)`. No other task depends on these (UI-only, last functional task before final verification).

- [ ] **Step 1: Add the two new setter methods**

In `App/Views/SettingsViewModel.swift`, add these methods (anywhere among the other `set...` methods, e.g. right after `setTransitionStyle`):

```swift
    func setWallpaperMode(_ mode: WallpaperMode) {
        mutate { $0.wallpaperMode = mode }
    }

    func setVintagePrintsSettings(_ settings: VintagePrintsSettings) {
        mutate { $0.vintagePrints = settings }
    }
```

- [ ] **Step 2: Add the Wallpaper Mode picker and mode-conditional content**

Replace the full contents of `App/Views/LayoutView.swift`:

```swift
// App/Views/LayoutView.swift
import SwiftUI
import WallpaperEngineKit

struct LayoutView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Layout").font(.title2).bold()

            Picker("Wallpaper Mode", selection: Binding(
                get: { viewModel.settings.wallpaperMode },
                set: { viewModel.setWallpaperMode($0) }
            )) {
                Text("Masonry Grid").tag(WallpaperMode.masonryGrid)
                Text("Vintage Prints").tag(WallpaperMode.vintagePrints)
            }
            .pickerStyle(.segmented)

            switch viewModel.settings.wallpaperMode {
            case .masonryGrid:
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

            case .vintagePrints:
                let vintagePrints = viewModel.settings.vintagePrints
                VStack(alignment: .leading) {
                    Text("Scene Duration: \(Int(vintagePrints.sceneDurationSeconds))s")
                    Slider(value: Binding(
                        get: { vintagePrints.sceneDurationSeconds },
                        set: { var s = vintagePrints; s.sceneDurationSeconds = $0; viewModel.setVintagePrintsSettings(s) }
                    ), in: 5...60)
                }
            }
        }
        .padding()
    }
}
```

- [ ] **Step 3: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 4: Run the package test suite as a regression check**

Run: `swift test`
Expected: all tests pass, 0 failures (53 tests -- App-target-only change).

- [ ] **Step 5: Commit**

```bash
git add App/Views/SettingsViewModel.swift App/Views/LayoutView.swift
git commit -m "feat: add Wallpaper Mode picker and Scene Duration slider to Layout settings"
```

---

### Task 10: Final full verification

**Files:** none (verification only).

- [ ] **Step 1: Full package test suite**

Run: `swift test`
Expected: all tests pass, 0 failures (53 tests total).

- [ ] **Step 2: Full App build**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Manual GUI verification checklist**

Launch the built app with a real photo collection configured (at least 8-10 photos, to exercise the full background-print-count range), then:

1. Switch Wallpaper Mode to Vintage Prints; confirm a scattered pile of desaturated white-bordered prints appears with one color print on top.
2. Watch the focal print for at least one full scene duration; confirm it slowly zooms/twists, then the whole scene crossfades to an entirely new pile of different photos/placements.
3. Toggle Pause (status bar menu) while a scene is active; confirm the focal print's zoom freezes and the scene stops swapping; Resume and confirm it continues smoothly rather than jumping.
4. If a second monitor is available, confirm both screens show the identical scene (same photos, same placements) at all times.
5. Switch back to Masonry Grid mode and confirm the existing tile system (all 4 remaining transition styles) still works exactly as before -- regression check on this plan's Task 1 removal of the per-tile Vintage Prints animator.
6. Adjust the Scene Duration slider and confirm scenes start changing at roughly the new interval.

This step has no automated command -- confirm each point with the user (who has the real hardware and photo library) before considering this plan complete, consistent with how every other manual-only behavior in this project (multi-monitor placement, the crossfade glitch, the original transition animators) was verified live.
