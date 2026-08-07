# Transition Animations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make all 5 `TransitionStyle` options (Crossfade, Shifting Tiles, Ken Burns, Blur Dissolve, and new Vintage Prints) produce real, visually distinct per-tile photo-swap animations, instead of every style silently falling back to a plain crossfade.

**Architecture:** Extract the crossfade logic currently hardcoded in `TileView.swap()` into a small protocol, `TileTransitionAnimator`, with one concrete implementation per style living in its own file under `App/Transitions/`. `TileView` shrinks to owning its CALayers and delegating to whichever animator the active `TransitionStyle` resolves to via a factory. Pure-math helpers with no AppKit/CALayer dependency (Ken Burns pan/zoom keyframes, Vintage Prints tilt angle and peek offset) live in `WallpaperEngineKit` so they can be unit tested; the animators themselves (CALayer/Core Animation code) live in the App target and are verified via `xcodebuild` + manual GUI testing, matching this project's existing precedent for `TileView`/`DesktopWindowController`.

**Tech Stack:** Swift 6, AppKit, Core Animation (`CALayer`, `CATransaction`, `CABasicAnimation`, `CAKeyframeAnimation`), Core Image (`CIFilter` for Blur Dissolve and Vintage Prints' desaturation), Swift Package Manager (`WallpaperEngineKit` target + XCTest), `xcodebuild` for the App target.

## Global Constraints

- Transition style remains a single global setting applied to every tile (no per-tile/per-swap randomization across styles).
- No new user-facing sliders. The existing Timing sliders (swap interval, fade duration, stagger, speed multiplier) are the only tunable knobs and apply uniformly across all 5 styles; style-specific parameters (Ken Burns zoom range, Vintage Prints tilt range, Blur Dissolve peak radius) are fixed constants in code.
- Ken Burns' continuous idle animation must freeze/resume alongside `TileScheduler`'s pause-on-battery / pause-when-not-visible behavior via `DesktopWindowController.setPaused(_:)`.
- Adding a 6th style later must require only one new file + one enum case — no changes to existing animator files.
- Pure-math helpers get unit tests (following existing `TimingSettingsTests` bounds-check style: call many times, assert results stay within the documented range). CALayer/Core Animation visual behavior is verified via `xcodebuild` build success + manual GUI testing, not XCTest — this matches how `TileView`'s existing crossfade was verified throughout this project.
- Every `swift test` run must stay at 100% passing (currently 38/38 before this plan starts) and every `xcodebuild` step must end in `** BUILD SUCCEEDED **`.

---

### Task 1: Add the `.vintagePrints` case to `TransitionStyle`

**Files:**
- Modify: `Sources/WallpaperEngineKit/Transitions/TransitionStyle.swift`
- Modify: `Tests/WallpaperEngineKitTests/Transitions/TimingSettingsTests.swift:27-30`

**Interfaces:**
- Consumes: nothing new.
- Produces: `TransitionStyle.vintagePrints` (rawValue `"vintagePrints"`), consumed by every later task's animator factory and the Settings UI.

- [ ] **Step 1: Write the failing test**

Update the existing test (it currently asserts 4 cases):

```swift
// Tests/WallpaperEngineKitTests/Transitions/TimingSettingsTests.swift
func testTransitionStyleHasFiveCases() {
    XCTAssertEqual(TransitionStyle.allCases.count, 5)
    XCTAssertEqual(TransitionStyle.crossfade.rawValue, "crossfade")
    XCTAssertEqual(TransitionStyle.vintagePrints.rawValue, "vintagePrints")
}
```

Replace the old `testTransitionStyleHasFourCases` function (same file, lines 27-30) with this one.

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter TimingSettingsTests`
Expected: FAIL — either a compile error (`vintagePrints` doesn't exist yet) or `XCTAssertEqual failed: ("4") is not equal to ("5")`.

- [ ] **Step 3: Add the new case**

```swift
// Sources/WallpaperEngineKit/Transitions/TransitionStyle.swift
import Foundation

/// Global transition applied on every tile swap.
public enum TransitionStyle: String, Codable, CaseIterable {
    case crossfade
    case slide
    case kenBurns
    case blurDissolve
    case vintagePrints
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter TimingSettingsTests`
Expected: PASS (all tests in the file, including the renamed one).

- [ ] **Step 5: Run the full test suite to check for regressions**

Run: `swift test`
Expected: all tests pass (38 existing + this change = still all green; no count assertion elsewhere in the suite should reference "4 cases" — confirm with `grep -rn "allCases.count" Tests/` if unsure).

- [ ] **Step 6: Commit**

```bash
git add Sources/WallpaperEngineKit/Transitions/TransitionStyle.swift Tests/WallpaperEngineKitTests/Transitions/TimingSettingsTests.swift
git commit -m "feat: add vintagePrints transition style case"
```

---

### Task 2: Ken Burns pure-math helpers

**Files:**
- Create: `Sources/WallpaperEngineKit/Transitions/KenBurnsMath.swift`
- Modify: `Sources/WallpaperEngineKit/Transitions/TimingSettings.swift`
- Test: `Tests/WallpaperEngineKitTests/Transitions/KenBurnsMathTests.swift`

**Interfaces:**
- Consumes: nothing new.
- Produces: `KenBurnsMath.PanZoomKeyframe` (struct with `startScale/endScale: CGFloat`, `startOffsetFraction/endOffsetFraction: CGVector`), `KenBurnsMath.randomPanZoom(scaleRange:maxPanFraction:) -> PanZoomKeyframe`, `KenBurnsMath.defaultScaleRange`, `KenBurnsMath.defaultMaxPanFraction`. Also `TimingSettings.effectiveMaxSwapInterval() -> Double`. All consumed by Task 7's `KenBurnsAnimator` and Task 11's `DesktopWindowController` change.

- [ ] **Step 1: Write the failing tests**

```swift
// Tests/WallpaperEngineKitTests/Transitions/KenBurnsMathTests.swift
import XCTest
@testable import WallpaperEngineKit

final class KenBurnsMathTests: XCTestCase {
    func testRandomPanZoomStaysWithinScaleRange() {
        let range: ClosedRange<CGFloat> = 1.0...1.2
        for _ in 0..<200 {
            let keyframe = KenBurnsMath.randomPanZoom(scaleRange: range, maxPanFraction: 0.1)
            XCTAssertTrue(range.contains(keyframe.startScale))
            XCTAssertTrue(range.contains(keyframe.endScale))
        }
    }

    func testRandomPanZoomStaysWithinPanFraction() {
        let maxPan: CGFloat = 0.05
        for _ in 0..<200 {
            let keyframe = KenBurnsMath.randomPanZoom(scaleRange: 1.0...1.0, maxPanFraction: maxPan)
            XCTAssertLessThanOrEqual(abs(keyframe.startOffsetFraction.dx), maxPan)
            XCTAssertLessThanOrEqual(abs(keyframe.startOffsetFraction.dy), maxPan)
            XCTAssertLessThanOrEqual(abs(keyframe.endOffsetFraction.dx), maxPan)
            XCTAssertLessThanOrEqual(abs(keyframe.endOffsetFraction.dy), maxPan)
        }
    }

    func testDefaultsMatchDesignSpecValues() {
        XCTAssertEqual(KenBurnsMath.defaultScaleRange, 1.0...1.12)
        XCTAssertEqual(KenBurnsMath.defaultMaxPanFraction, 0.06, accuracy: 0.001)
    }

    func testEffectiveMaxSwapIntervalScalesWithSpeedMultiplier() {
        var settings = TimingSettings.default
        settings.animationSpeedMultiplier = 2.0
        XCTAssertEqual(settings.effectiveMaxSwapInterval(), settings.swapIntervalMaxSeconds / 2.0, accuracy: 0.001)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `swift test --filter KenBurnsMathTests`
Expected: FAIL to compile (`KenBurnsMath` doesn't exist, `effectiveMaxSwapInterval` doesn't exist).

- [ ] **Step 3: Implement `KenBurnsMath`**

```swift
// Sources/WallpaperEngineKit/Transitions/KenBurnsMath.swift
import CoreGraphics

/// Pure-math helpers for the Ken Burns transition style: computing a random
/// pan/zoom keyframe pair with no CALayer/AppKit dependency, so it can be
/// unit tested without a windowing system. The App target's `KenBurnsAnimator`
/// converts the returned fractions into an actual `CATransform3D`.
public enum KenBurnsMath {
    public struct PanZoomKeyframe: Equatable {
        public let startScale: CGFloat
        public let endScale: CGFloat
        /// Pan offsets are fractions of the tile's size (e.g. 0.03 = 3% of
        /// width/height), so callers multiply by the tile's actual bounds
        /// to get a point offset.
        public let startOffsetFraction: CGVector
        public let endOffsetFraction: CGVector
    }

    /// Subtle 0%-12% zoom range, matching the design spec's "scale range
    /// ~1.0-1.12" mechanics description.
    public static let defaultScaleRange: ClosedRange<CGFloat> = 1.0...1.12
    /// Max pan distance as a fraction of tile size, in either axis.
    public static let defaultMaxPanFraction: CGFloat = 0.06

    /// Produces a random start/end scale + pan pair within the given bounds.
    /// Start and end are independently randomized so every swap looks
    /// different. `scaleRange` and `maxPanFraction` are parameters (rather
    /// than hardcoded) so tests can exercise tight/trivial ranges.
    public static func randomPanZoom(
        scaleRange: ClosedRange<CGFloat> = defaultScaleRange,
        maxPanFraction: CGFloat = defaultMaxPanFraction
    ) -> PanZoomKeyframe {
        func randomOffset() -> CGVector {
            CGVector(
                dx: CGFloat.random(in: -maxPanFraction...maxPanFraction),
                dy: CGFloat.random(in: -maxPanFraction...maxPanFraction)
            )
        }
        return PanZoomKeyframe(
            startScale: CGFloat.random(in: scaleRange),
            endScale: CGFloat.random(in: scaleRange),
            startOffsetFraction: randomOffset(),
            endOffsetFraction: randomOffset()
        )
    }
}
```

- [ ] **Step 4: Add `effectiveMaxSwapInterval()` to `TimingSettings`**

Add this method inside the `TimingSettings` struct, right after `randomizedSwapInterval()`:

```swift
    /// The configured max swap interval after applying the global speed
    /// multiplier. Used as a safe upper-bound duration for continuously-
    /// animating transition styles (Ken Burns) so their idle animation
    /// covers at least as long as a tile is likely to sit before its next
    /// swap.
    public func effectiveMaxSwapInterval() -> Double {
        swapIntervalMaxSeconds / animationSpeedMultiplier
    }
```

- [ ] **Step 5: Run tests to verify they pass**

Run: `swift test --filter KenBurnsMathTests`
Expected: PASS.

- [ ] **Step 6: Run the full test suite**

Run: `swift test`
Expected: all tests pass.

- [ ] **Step 7: Commit**

```bash
git add Sources/WallpaperEngineKit/Transitions/KenBurnsMath.swift Sources/WallpaperEngineKit/Transitions/TimingSettings.swift Tests/WallpaperEngineKitTests/Transitions/KenBurnsMathTests.swift
git commit -m "feat: add Ken Burns pan/zoom math helpers"
```

---

### Task 3: Vintage Prints pure-math helpers

**Files:**
- Create: `Sources/WallpaperEngineKit/Transitions/VintagePrintsMath.swift`
- Test: `Tests/WallpaperEngineKitTests/Transitions/VintagePrintsMathTests.swift`

**Interfaces:**
- Consumes: nothing new.
- Produces: `VintagePrintsMath.randomTiltDegrees(range:) -> Double`, `VintagePrintsMath.defaultTiltRangeDegrees`, `VintagePrintsMath.peekOffset(tileSize:fraction:) -> CGPoint`, `VintagePrintsMath.defaultPeekOffsetFraction`. Consumed by Task 9's `VintagePrintsAnimator`.

- [ ] **Step 1: Write the failing tests**

```swift
// Tests/WallpaperEngineKitTests/Transitions/VintagePrintsMathTests.swift
import XCTest
@testable import WallpaperEngineKit

final class VintagePrintsMathTests: XCTestCase {
    func testRandomTiltStaysWithinRange() {
        let range = -6.0...6.0
        for _ in 0..<200 {
            let tilt = VintagePrintsMath.randomTiltDegrees(range: range)
            XCTAssertTrue(range.contains(tilt))
        }
    }

    func testDefaultTiltRangeMatchesDesignSpec() {
        XCTAssertEqual(VintagePrintsMath.defaultTiltRangeDegrees, -6...6)
    }

    func testPeekOffsetScalesWithTileSizeAndFraction() {
        let size = CGSize(width: 200, height: 100)
        let offset = VintagePrintsMath.peekOffset(tileSize: size, fraction: 0.1)
        XCTAssertEqual(offset.x, 20, accuracy: 0.001)
        XCTAssertEqual(offset.y, -10, accuracy: 0.001)
    }

    func testPeekOffsetUsesDefaultFractionWhenOmitted() {
        let size = CGSize(width: 100, height: 100)
        let offset = VintagePrintsMath.peekOffset(tileSize: size)
        XCTAssertEqual(offset.x, size.width * VintagePrintsMath.defaultPeekOffsetFraction, accuracy: 0.001)
    }
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `swift test --filter VintagePrintsMathTests`
Expected: FAIL to compile (`VintagePrintsMath` doesn't exist yet).

- [ ] **Step 3: Implement `VintagePrintsMath`**

```swift
// Sources/WallpaperEngineKit/Transitions/VintagePrintsMath.swift
import CoreGraphics

/// Pure-math helpers for the Vintage Prints transition style, modeled on
/// macOS's classic "Vintage Prints" screensaver: a new full-color print
/// dropped at a slight random tilt, with the previous print desaturated and
/// peeking out from behind it.
public enum VintagePrintsMath {
    /// Random tilt range applied to the newly-revealed print, in degrees.
    public static let defaultTiltRangeDegrees: ClosedRange<Double> = -6...6

    /// A random tilt angle in degrees within the given range.
    public static func randomTiltDegrees(range: ClosedRange<Double> = defaultTiltRangeDegrees) -> Double {
        Double.random(in: range)
    }

    /// Fraction of tile size the previous (now-desaturated) print is nudged
    /// down-and-right so it's visible peeking out from behind the new print.
    public static let defaultPeekOffsetFraction: CGFloat = 0.08

    /// The peek offset in points for a tile of the given size. Negative `y`
    /// moves the layer down in AppKit/CALayer's y-up coordinate space.
    public static func peekOffset(tileSize: CGSize, fraction: CGFloat = defaultPeekOffsetFraction) -> CGPoint {
        CGPoint(x: tileSize.width * fraction, y: -tileSize.height * fraction)
    }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `swift test --filter VintagePrintsMathTests`
Expected: PASS.

- [ ] **Step 5: Run the full test suite**

Run: `swift test`
Expected: all tests pass.

- [ ] **Step 6: Commit**

```bash
git add Sources/WallpaperEngineKit/Transitions/VintagePrintsMath.swift Tests/WallpaperEngineKitTests/Transitions/VintagePrintsMathTests.swift
git commit -m "feat: add Vintage Prints tilt/peek-offset math helpers"
```

---

### Task 4: `TileLayers` wrapper and `TileTransitionAnimator` protocol

**Files:**
- Create: `App/Transitions/TileLayers.swift`
- Create: `App/Transitions/TileTransitionAnimator.swift`

**Interfaces:**
- Consumes: `CALayer`, `CGRect` (AppKit/CoreGraphics only, no `WallpaperEngineKit` types needed here).
- Produces: `struct TileLayers { let containerLayer: CALayer; let frontLayer: CALayer; let backLayer: CALayer; let peekLayer: CALayer; let bounds: CGRect }` and `protocol TileTransitionAnimator { func beginTransition(tile: TileLayers, from: CGImage?, to: CGImage, duration: TimeInterval, completion: @escaping () -> Void); func beginIdleAnimation(tile: TileLayers, estimatedDuration: TimeInterval); func pauseIdleAnimation(tile: TileLayers); func resumeIdleAnimation(tile: TileLayers) }` with a default (no-op) extension for the three idle-animation methods. Consumed by every animator (Tasks 5-9), the factory (Task 10), and `TileView` (Task 10).

- [ ] **Step 1: Implement `TileLayers`**

```swift
// App/Transitions/TileLayers.swift
import AppKit

/// Bundles the CALayers a `TileTransitionAnimator` is allowed to touch, so
/// animators don't need a reference to the whole `TileView`.
///
/// - `containerLayer` is the TileView's own backing layer, used for
///   whole-tile styling (e.g. Vintage Prints' white print border/background).
/// - `frontLayer` holds the currently-visible photo.
/// - `backLayer` holds the incoming photo during a transition.
/// - `peekLayer` sits behind both, used by styles that show a partial glimpse
///   of a previous photo (Vintage Prints); unused (opacity 0) by every other
///   style.
/// - `bounds` is the tile's current size in points, used by animators that
///   compute offsets/insets relative to tile size (e.g. Shifting Tiles'
///   slide distance, Vintage Prints' peek offset).
struct TileLayers {
    let containerLayer: CALayer
    let frontLayer: CALayer
    let backLayer: CALayer
    let peekLayer: CALayer
    let bounds: CGRect
}
```

- [ ] **Step 2: Implement `TileTransitionAnimator`**

```swift
// App/Transitions/TileTransitionAnimator.swift
import AppKit

/// One pluggable per-tile photo-swap animation style. Concrete types live in
/// their own file under `App/Transitions/` (`CrossfadeAnimator`,
/// `ShiftingTilesAnimator`, `KenBurnsAnimator`, `BlurDissolveAnimator`,
/// `VintagePrintsAnimator`) and are resolved from a `TransitionStyle` via
/// `TileTransitionAnimatorFactory`. Adding a 6th style requires only a new
/// conforming type + one new `TransitionStyle` case + one factory branch --
/// no changes to any existing animator.
protocol TileTransitionAnimator {
    /// Performs the transition itself: `oldImage` (currently on frontLayer,
    /// nil the very first time a tile is ever populated) to `newImage`
    /// (currently loaded but not yet shown). Must call `completion` once the
    /// promote-to-front step is complete and it's safe for the caller to
    /// start any idle animation (mirrors the existing crossfade's
    /// `CATransaction` completion-block pattern, including disabling
    /// implicit actions on the final layer-property assignment to avoid
    /// replaying an unwanted second animation).
    func beginTransition(
        tile: TileLayers,
        from oldImage: CGImage?,
        to newImage: CGImage,
        duration: TimeInterval,
        completion: @escaping () -> Void
    )

    /// Called once, right after `beginTransition`'s completion fires, for
    /// styles that keep animating while the photo is on screen (Ken Burns).
    /// `estimatedDuration` is a safe upper-bound duration (the configured max
    /// swap interval) since the exact time until the next swap isn't known in
    /// advance. Default: no-op.
    func beginIdleAnimation(tile: TileLayers, estimatedDuration: TimeInterval)

    /// Freezes any idle animation in place (used when the wallpaper pauses
    /// on battery / when not visible). Default: no-op.
    func pauseIdleAnimation(tile: TileLayers)

    /// Resumes a previously-paused idle animation from where it left off.
    /// Default: no-op.
    func resumeIdleAnimation(tile: TileLayers)
}

extension TileTransitionAnimator {
    func beginIdleAnimation(tile: TileLayers, estimatedDuration: TimeInterval) {}
    func pauseIdleAnimation(tile: TileLayers) {}
    func resumeIdleAnimation(tile: TileLayers) {}
}
```

- [ ] **Step 3: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`. These two files aren't referenced by anything yet, so this just confirms they compile standalone.

- [ ] **Step 4: Commit**

```bash
git add App/Transitions/TileLayers.swift App/Transitions/TileTransitionAnimator.swift
git commit -m "feat: add TileLayers wrapper and TileTransitionAnimator protocol"
```

---

### Task 5: `CrossfadeAnimator`

**Files:**
- Create: `App/Transitions/CrossfadeAnimator.swift`

**Interfaces:**
- Consumes: `TileLayers`, `TileTransitionAnimator` (Task 4).
- Produces: `final class CrossfadeAnimator: TileTransitionAnimator`, consumed by Task 10's factory and (as a fallback) Task 8's `BlurDissolveAnimator`.

- [ ] **Step 1: Implement `CrossfadeAnimator`**

This is the existing crossfade logic from `TileView.swap()` (including the completion-block glitch fix already shipped), moved into its own type and adapted to call `completion()`:

```swift
// App/Transitions/CrossfadeAnimator.swift
import AppKit

/// Plain opacity crossfade between the old and new photo. This is the
/// original, always-available transition style; every other animator falls
/// back to this behavior if its own effect can't be set up for some reason.
final class CrossfadeAnimator: TileTransitionAnimator {
    func beginTransition(
        tile: TileLayers,
        from oldImage: CGImage?,
        to newImage: CGImage,
        duration: TimeInterval,
        completion: @escaping () -> Void
    ) {
        tile.backLayer.contents = newImage
        tile.backLayer.opacity = 0

        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setCompletionBlock {
            // Promote back->front with implicit animations disabled: these
            // values are already visually correct (backLayer is at opacity 1,
            // frontLayer at opacity 0) from the crossfade that just finished,
            // so re-applying them under a default (animated) transaction
            // would replay a second, unwanted ease animation and glitch.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            tile.frontLayer.contents = newImage
            tile.frontLayer.opacity = 1
            tile.backLayer.opacity = 0
            CATransaction.commit()
            completion()
        }
        tile.backLayer.opacity = 1
        tile.frontLayer.opacity = 0
        CATransaction.commit()
    }
}
```

- [ ] **Step 2: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add App/Transitions/CrossfadeAnimator.swift
git commit -m "feat: add CrossfadeAnimator"
```

---

### Task 6: `ShiftingTilesAnimator`

**Files:**
- Create: `App/Transitions/ShiftingTilesAnimator.swift`

**Interfaces:**
- Consumes: `TileLayers`, `TileTransitionAnimator` (Task 4).
- Produces: `final class ShiftingTilesAnimator: TileTransitionAnimator`, consumed by Task 10's factory.

- [ ] **Step 1: Implement `ShiftingTilesAnimator`**

```swift
// App/Transitions/ShiftingTilesAnimator.swift
import AppKit

/// The new photo slides in from a randomly chosen edge (up/down/left/right)
/// while the old photo slides out the opposite edge, both moving together by
/// the same distance (the tile's full width or height).
final class ShiftingTilesAnimator: TileTransitionAnimator {
    func beginTransition(
        tile: TileLayers,
        from oldImage: CGImage?,
        to newImage: CGImage,
        duration: TimeInterval,
        completion: @escaping () -> Void
    ) {
        let directions: [CGVector] = [
            CGVector(dx: tile.bounds.width, dy: 0),
            CGVector(dx: -tile.bounds.width, dy: 0),
            CGVector(dx: 0, dy: tile.bounds.height),
            CGVector(dx: 0, dy: -tile.bounds.height),
        ]
        let delta = directions.randomElement() ?? CGVector(dx: tile.bounds.width, dy: 0)
        let basePosition = tile.frontLayer.position

        tile.backLayer.contents = newImage
        tile.backLayer.opacity = 1
        tile.frontLayer.opacity = 1
        // Start the incoming photo offset by `delta` and the outgoing photo
        // at its normal position; both animate toward/away from
        // `basePosition` by the same delta so they move in lockstep.
        tile.backLayer.position = CGPoint(x: basePosition.x + delta.dx, y: basePosition.y + delta.dy)
        tile.frontLayer.position = basePosition

        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setCompletionBlock {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            tile.frontLayer.contents = newImage
            tile.frontLayer.position = basePosition
            tile.frontLayer.opacity = 1
            tile.backLayer.position = basePosition
            tile.backLayer.opacity = 0
            CATransaction.commit()
            completion()
        }
        tile.frontLayer.position = CGPoint(x: basePosition.x - delta.dx, y: basePosition.y - delta.dy)
        tile.backLayer.position = basePosition
        CATransaction.commit()
    }
}
```

- [ ] **Step 2: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add App/Transitions/ShiftingTilesAnimator.swift
git commit -m "feat: add ShiftingTilesAnimator"
```

---

### Task 7: `KenBurnsAnimator`

**Files:**
- Create: `App/Transitions/KenBurnsAnimator.swift`

**Interfaces:**
- Consumes: `TileLayers`, `TileTransitionAnimator` (Task 4); `KenBurnsMath.randomPanZoom()`, `KenBurnsMath.PanZoomKeyframe` (Task 2, from `WallpaperEngineKit`).
- Produces: `final class KenBurnsAnimator: TileTransitionAnimator`, consumed by Task 10's factory. Its `pauseIdleAnimation`/`resumeIdleAnimation` overrides are consumed by Task 11's `DesktopWindowController.setPaused(_:)` wiring.

- [ ] **Step 1: Implement `KenBurnsAnimator`**

```swift
// App/Transitions/KenBurnsAnimator.swift
import AppKit
import WallpaperEngineKit

/// A quick crossfade swap, then a continuous slow pan/zoom on the front
/// layer while the photo stays on screen -- mirroring macOS's classic Ken
/// Burns-style screensaver look.
final class KenBurnsAnimator: TileTransitionAnimator {
    private static let idleAnimationKey = "kenBurnsIdle"
    /// The swap itself uses only a fraction of the configured fade duration
    /// so it stays snappy; most of the visual interest comes from the idle
    /// pan/zoom that starts right after.
    private static let swapDurationFraction: TimeInterval = 0.5

    func beginTransition(
        tile: TileLayers,
        from oldImage: CGImage?,
        to newImage: CGImage,
        duration: TimeInterval,
        completion: @escaping () -> Void
    ) {
        let swapDuration = duration * Self.swapDurationFraction
        tile.backLayer.contents = newImage
        tile.backLayer.opacity = 0

        CATransaction.begin()
        CATransaction.setAnimationDuration(swapDuration)
        CATransaction.setCompletionBlock {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            tile.frontLayer.contents = newImage
            tile.frontLayer.opacity = 1
            tile.backLayer.opacity = 0
            // Reset any transform left over from the previous photo's pan/
            // zoom before starting the new one's idle animation.
            tile.frontLayer.transform = CATransform3DIdentity
            CATransaction.commit()
            completion()
        }
        tile.backLayer.opacity = 1
        tile.frontLayer.opacity = 0
        CATransaction.commit()
    }

    func beginIdleAnimation(tile: TileLayers, estimatedDuration: TimeInterval) {
        let keyframe = KenBurnsMath.randomPanZoom()
        let size = tile.bounds.size
        let startTransform = CATransform3DConcat(
            CATransform3DMakeTranslation(
                keyframe.startOffsetFraction.dx * size.width,
                keyframe.startOffsetFraction.dy * size.height,
                0
            ),
            CATransform3DMakeScale(keyframe.startScale, keyframe.startScale, 1)
        )
        let endTransform = CATransform3DConcat(
            CATransform3DMakeTranslation(
                keyframe.endOffsetFraction.dx * size.width,
                keyframe.endOffsetFraction.dy * size.height,
                0
            ),
            CATransform3DMakeScale(keyframe.endScale, keyframe.endScale, 1)
        )

        tile.frontLayer.transform = startTransform
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = NSValue(caTransform3D: startTransform)
        animation.toValue = NSValue(caTransform3D: endTransform)
        animation.duration = estimatedDuration
        animation.fillMode = .forwards
        animation.isRemovedOnCompletion = false
        tile.frontLayer.add(animation, forKey: Self.idleAnimationKey)
    }

    func pauseIdleAnimation(tile: TileLayers) {
        let layer = tile.frontLayer
        guard layer.speed != 0 else { return }
        let pausedTime = layer.convertTime(CACurrentMediaTime(), from: nil)
        layer.speed = 0
        layer.timeOffset = pausedTime
    }

    func resumeIdleAnimation(tile: TileLayers) {
        let layer = tile.frontLayer
        guard layer.speed == 0 else { return }
        let pausedTime = layer.timeOffset
        layer.speed = 1
        layer.timeOffset = 0
        layer.beginTime = 0
        let timeSincePause = layer.convertTime(CACurrentMediaTime(), from: nil) - pausedTime
        layer.beginTime = timeSincePause
    }
}
```

- [ ] **Step 2: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add App/Transitions/KenBurnsAnimator.swift
git commit -m "feat: add KenBurnsAnimator with pause/resume support"
```

---

### Task 8: `BlurDissolveAnimator`

**Files:**
- Create: `App/Transitions/BlurDissolveAnimator.swift`

**Interfaces:**
- Consumes: `TileLayers`, `TileTransitionAnimator` (Task 4), `CrossfadeAnimator` (Task 5, as a fallback).
- Produces: `final class BlurDissolveAnimator: TileTransitionAnimator`, consumed by Task 10's factory.

- [ ] **Step 1: Implement `BlurDissolveAnimator`**

```swift
// App/Transitions/BlurDissolveAnimator.swift
import AppKit
import CoreImage

/// Same opacity crossfade as Crossfade, plus a Gaussian blur that ramps up
/// to a peak radius and back down to zero across the same duration.
final class BlurDissolveAnimator: TileTransitionAnimator {
    private static let peakBlurRadius: Double = 10
    private static let filterName = "blurDissolveFilter"

    func beginTransition(
        tile: TileLayers,
        from oldImage: CGImage?,
        to newImage: CGImage,
        duration: TimeInterval,
        completion: @escaping () -> Void
    ) {
        guard let frontBlur = CIFilter(name: "CIGaussianBlur"),
              let backBlur = CIFilter(name: "CIGaussianBlur")
        else {
            // CIGaussianBlur is a standard system filter that should always
            // be available; if it's ever missing, degrade gracefully to a
            // plain crossfade rather than leaving the tile stuck.
            CrossfadeAnimator().beginTransition(tile: tile, from: oldImage, to: newImage, duration: duration, completion: completion)
            return
        }
        frontBlur.name = Self.filterName
        backBlur.name = Self.filterName
        frontBlur.setValue(0, forKey: kCIInputRadiusKey)
        backBlur.setValue(0, forKey: kCIInputRadiusKey)
        tile.frontLayer.filters = [frontBlur]
        tile.backLayer.filters = [backBlur]

        tile.backLayer.contents = newImage
        tile.backLayer.opacity = 0

        // Addressing a CIFilter's parameter via "filters.<name>.<key>" is
        // the standard Core Animation pattern for animating a named filter
        // attached to a layer.
        let blurAnimation = CAKeyframeAnimation(keyPath: "filters.\(Self.filterName).inputRadius")
        blurAnimation.values = [0, Self.peakBlurRadius, 0]
        blurAnimation.keyTimes = [0, 0.5, 1]
        blurAnimation.duration = duration
        tile.frontLayer.add(blurAnimation, forKey: "blurRadius")
        tile.backLayer.add(blurAnimation, forKey: "blurRadius")

        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setCompletionBlock {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            tile.frontLayer.contents = newImage
            tile.frontLayer.opacity = 1
            tile.backLayer.opacity = 0
            tile.frontLayer.filters = nil
            tile.backLayer.filters = nil
            CATransaction.commit()
            completion()
        }
        tile.backLayer.opacity = 1
        tile.frontLayer.opacity = 0
        CATransaction.commit()
    }
}
```

- [ ] **Step 2: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add App/Transitions/BlurDissolveAnimator.swift
git commit -m "feat: add BlurDissolveAnimator"
```

---

### Task 9: `VintagePrintsAnimator`

**Files:**
- Create: `App/Transitions/VintagePrintsAnimator.swift`

**Interfaces:**
- Consumes: `TileLayers`, `TileTransitionAnimator` (Task 4); `VintagePrintsMath.randomTiltDegrees()`, `VintagePrintsMath.peekOffset(tileSize:)` (Task 3, from `WallpaperEngineKit`).
- Produces: `final class VintagePrintsAnimator: TileTransitionAnimator`, consumed by Task 10's factory.

- [ ] **Step 1: Implement `VintagePrintsAnimator`**

```swift
// App/Transitions/VintagePrintsAnimator.swift
import AppKit
import CoreImage
import WallpaperEngineKit

/// Modeled on macOS's classic "Vintage Prints" screensaver: each tile gets a
/// white polaroid-style border. On swap, the new photo appears at a small
/// random tilt in full color; the previous photo moves behind it,
/// desaturated and nudged down-and-right so it peeks out. Stack depth is
/// capped at 2 (current + one peeking) -- whatever was already peeking is
/// simply replaced, not accumulated.
final class VintagePrintsAnimator: TileTransitionAnimator {
    /// Border inset as a fraction of the tile's shorter side.
    private static let borderInsetFraction: CGFloat = 0.06
    /// Extra bottom margin (classic polaroid look), as a multiple of the
    /// side/top inset.
    private static let bottomMarginMultiplier: CGFloat = 1.4

    func beginTransition(
        tile: TileLayers,
        from oldImage: CGImage?,
        to newImage: CGImage,
        duration: TimeInterval,
        completion: @escaping () -> Void
    ) {
        applyPrintBorder(tile: tile)

        if let previousImage = oldImage {
            tile.peekLayer.contents = previousImage
            tile.peekLayer.opacity = 1
            tile.peekLayer.filters = [CIFilter(name: "CIPhotoEffectMono")].compactMap { $0 }
            let peekOffset = VintagePrintsMath.peekOffset(tileSize: tile.bounds.size)
            tile.peekLayer.setAffineTransform(CGAffineTransform(translationX: peekOffset.x, y: peekOffset.y))
        }

        let tiltDegrees = VintagePrintsMath.randomTiltDegrees()
        let tiltTransform = CGAffineTransform(rotationAngle: tiltDegrees * .pi / 180)
        tile.backLayer.contents = newImage
        tile.backLayer.opacity = 0
        tile.backLayer.setAffineTransform(tiltTransform)
        // frontLayer (the outgoing photo) keeps whatever tilt it already
        // has while it fades out -- only the incoming backLayer gets the
        // new tilt now; frontLayer is snapped to it in the completion block
        // below, once it's actually displaying the new photo.

        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setCompletionBlock {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            tile.frontLayer.contents = newImage
            tile.frontLayer.opacity = 1
            tile.frontLayer.setAffineTransform(tiltTransform)
            tile.backLayer.opacity = 0
            CATransaction.commit()
            completion()
        }
        tile.backLayer.opacity = 1
        tile.frontLayer.opacity = 0
        CATransaction.commit()
    }

    /// Gives the tile a white polaroid-style background and insets the
    /// photo layers within it. Re-applied on every swap so the border stays
    /// correct even if the tile was resized since the last swap.
    private func applyPrintBorder(tile: TileLayers) {
        tile.containerLayer.backgroundColor = NSColor.white.cgColor
        let inset = min(tile.bounds.width, tile.bounds.height) * Self.borderInsetFraction
        let insetRect = tile.bounds.insetBy(dx: inset, dy: inset * Self.bottomMarginMultiplier)
        tile.frontLayer.frame = insetRect
        tile.backLayer.frame = insetRect
        tile.peekLayer.frame = insetRect
    }
}
```

- [ ] **Step 2: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Commit**

```bash
git add App/Transitions/VintagePrintsAnimator.swift
git commit -m "feat: add VintagePrintsAnimator"
```

---

### Task 10: Factory + refactor `TileView` to delegate to animators

**Files:**
- Create: `App/Transitions/TileTransitionAnimatorFactory.swift`
- Modify: `App/TileView.swift` (full rewrite of the file's contents)

**Interfaces:**
- Consumes: `TransitionStyle` (`WallpaperEngineKit`, Task 1); `TileLayers`, `TileTransitionAnimator` (Task 4); `CrossfadeAnimator` (Task 5), `ShiftingTilesAnimator` (Task 6), `KenBurnsAnimator` (Task 7), `BlurDissolveAnimator` (Task 8), `VintagePrintsAnimator` (Task 9).
- Produces: `enum TileTransitionAnimatorFactory { static func makeAnimator(for style: TransitionStyle) -> TileTransitionAnimator }`. `TileView` gains `func setIdleAnimationPaused(_ paused: Bool)` (in addition to its existing `preload(url:completion:)` and `swap(to:style:duration:)`, whose signature is unchanged) -- `setIdleAnimationPaused` is consumed by Task 11's `DesktopWindowController.setPaused(_:)`.

- [ ] **Step 1: Implement `TileTransitionAnimatorFactory`**

```swift
// App/Transitions/TileTransitionAnimatorFactory.swift
import WallpaperEngineKit

/// Resolves a `TransitionStyle` to its concrete `TileTransitionAnimator`.
/// This is the only place that needs to change when a 6th style is added.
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
        case .vintagePrints:
            return VintagePrintsAnimator()
        }
    }
}
```

- [ ] **Step 2: Rewrite `TileView` to own a `peekLayer` and delegate to the current animator**

Replace the full contents of `App/TileView.swift`:

```swift
// App/TileView.swift
import AppKit
import WallpaperEngineKit

/// A single masonry tile. Owns the CALayers a `TileTransitionAnimator` draws
/// into (front/back/peek) and delegates the actual swap animation to
/// whichever animator the active `TransitionStyle` resolves to, via
/// `TileTransitionAnimatorFactory`.
final class TileView: NSView {
    private let frontLayer = CALayer()
    private let backLayer = CALayer()
    private let peekLayer = CALayer()
    private var pendingImage: CGImage?
    private var currentImage: CGImage?
    private var currentStyle: TransitionStyle?
    private var currentAnimator: TileTransitionAnimator = CrossfadeAnimator()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        peekLayer.contentsGravity = .resizeAspectFill
        backLayer.contentsGravity = .resizeAspectFill
        frontLayer.contentsGravity = .resizeAspectFill
        backLayer.opacity = 0
        peekLayer.opacity = 0
        // peekLayer is added first so it renders behind back/front, which
        // matches the layer stacking Vintage Prints relies on.
        layer?.addSublayer(peekLayer)
        layer?.addSublayer(backLayer)
        layer?.addSublayer(frontLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        // Full-bleed by default; animators that need a different frame
        // (Vintage Prints' inset border) re-apply their own frame on every
        // swap, so this default only matters right after a resize before
        // the next swap happens.
        frontLayer.frame = bounds
        backLayer.frame = bounds
        peekLayer.frame = bounds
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

    func swap(to url: URL, style: TransitionStyle, duration: TimeInterval, estimatedIdleDuration: TimeInterval) {
        guard let image = pendingImage else { return }
        pendingImage = nil

        if style != currentStyle {
            resetLayerAppearanceForStyleChange()
            currentAnimator = TileTransitionAnimatorFactory.makeAnimator(for: style)
            currentStyle = style
        }

        let oldImage = currentImage
        currentImage = image
        currentAnimator.beginTransition(tile: currentTileLayers(), from: oldImage, to: image, duration: duration) { [weak self] in
            guard let self else { return }
            self.currentAnimator.beginIdleAnimation(tile: self.currentTileLayers(), estimatedDuration: estimatedIdleDuration)
        }
    }

    /// Freezes or resumes the active style's idle animation (a no-op for
    /// every style except Ken Burns). Called by `DesktopWindowController`
    /// alongside pausing/resuming the swap scheduler.
    func setIdleAnimationPaused(_ paused: Bool) {
        let tile = currentTileLayers()
        if paused {
            currentAnimator.pauseIdleAnimation(tile: tile)
        } else {
            currentAnimator.resumeIdleAnimation(tile: tile)
        }
    }

    /// Clears any previous style's layer customization (Vintage Prints'
    /// white border/inset/rotation, Ken Burns' idle pan/zoom transform, Blur
    /// Dissolve's filters) so a newly-selected style starts from a clean,
    /// full-bleed state instead of inheriting stale appearance.
    private func resetLayerAppearanceForStyleChange() {
        currentAnimator.pauseIdleAnimation(tile: currentTileLayers())
        frontLayer.removeAllAnimations()
        backLayer.removeAllAnimations()
        frontLayer.transform = CATransform3DIdentity
        backLayer.transform = CATransform3DIdentity
        frontLayer.setAffineTransform(.identity)
        backLayer.setAffineTransform(.identity)
        frontLayer.filters = nil
        backLayer.filters = nil
        peekLayer.opacity = 0
        peekLayer.filters = nil
        layer?.backgroundColor = nil
        frontLayer.frame = bounds
        backLayer.frame = bounds
        peekLayer.frame = bounds
    }

    private func currentTileLayers() -> TileLayers {
        TileLayers(
            containerLayer: layer ?? CALayer(),
            frontLayer: frontLayer,
            backLayer: backLayer,
            peekLayer: peekLayer,
            bounds: bounds
        )
    }
}
```

Note: `swap(to:style:duration:estimatedIdleDuration:)`'s signature gained a 4th parameter compared to the original `swap(to:style:duration:)`. Task 11 updates `DesktopWindowController`'s one call site accordingly.

- [ ] **Step 3: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: fails only inside `DesktopWindowController.swift`'s existing call to `tileView.swap(to:style:duration:)` (now missing the required 4th argument) -- this is expected and fixed in Task 11. If it fails for any other reason (e.g. a typo in one of the new files), fix that before proceeding. `TotallyTiles.xcodeproj` is gitignored and regenerated locally by `xcodegen generate` from `project.yml`'s `sources: path: App`, which already covers the new `App/Transitions/` subdirectory -- no `project.yml` change is needed.

- [ ] **Step 4: Commit**

```bash
git add App/Transitions/TileTransitionAnimatorFactory.swift App/TileView.swift
git commit -m "feat: refactor TileView to delegate transitions to pluggable animators"
```

---

### Task 11: Wire pause/resume and the new `swap()` parameter through `DesktopWindowController`

**Files:**
- Modify: `App/DesktopWindowController.swift:59-65` (`setPaused(_:)`)
- Modify: `App/DesktopWindowController.swift:226-232` (`tileScheduler(_:tileID:shouldSwapTo:)`)

**Interfaces:**
- Consumes: `TileView.swap(to:style:duration:estimatedIdleDuration:)`, `TileView.setIdleAnimationPaused(_:)` (Task 10); `TimingSettings.effectiveMaxSwapInterval()` (Task 2).
- Produces: no new public API; this closes the loop so Ken Burns actually pauses/resumes and receives a real `estimatedIdleDuration`.

- [ ] **Step 1: Update `setPaused(_:)` to also freeze/resume idle animations**

```swift
    func setPaused(_ paused: Bool) {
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
    }
```

This replaces the existing `setPaused(_:)` method body (currently lines 59-65 of `App/DesktopWindowController.swift`).

- [ ] **Step 2: Pass `estimatedIdleDuration` at the `swap()` call site**

```swift
    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldSwapTo asset: ImageAsset) {
        let style = settingsStore.settings.transitionStyle
        let duration = settingsStore.settings.timing.effectiveFadeDuration()
        let estimatedIdleDuration = settingsStore.settings.timing.effectiveMaxSwapInterval()
        for tileViews in tileViewsByWindow {
            tileViews[tileID]?.swap(to: asset.url, style: style, duration: duration, estimatedIdleDuration: estimatedIdleDuration)
        }
    }
```

This replaces the existing `tileScheduler(_:tileID:shouldSwapTo:)` method body (currently lines 226-232).

- [ ] **Step 3: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 4: Run the full Swift package test suite as a regression check**

Run: `swift test`
Expected: all tests pass (this task only touches the App target, so this confirms no unrelated regression).

- [ ] **Step 5: Commit**

```bash
git add App/DesktopWindowController.swift
git commit -m "feat: pause/resume tile idle animations and pass estimated idle duration to swap"
```

---

### Task 12: Add "Vintage Prints" to the Settings picker, final full verification

**Files:**
- Modify: `App/Views/TransitionsView.swift:12-21`

**Interfaces:**
- Consumes: `TransitionStyle.vintagePrints` (Task 1).
- Produces: no new API; this is the last task, so it ends with a full-project verification pass.

- [ ] **Step 1: Add the 5th segment**

```swift
            Picker("Style", selection: Binding(
                get: { viewModel.settings.transitionStyle },
                set: { viewModel.setTransitionStyle($0) }
            )) {
                Text("Crossfade").tag(TransitionStyle.crossfade)
                Text("Shifting Tiles").tag(TransitionStyle.slide)
                Text("Zoom / Ken Burns").tag(TransitionStyle.kenBurns)
                Text("Blur Dissolve").tag(TransitionStyle.blurDissolve)
                Text("Vintage Prints").tag(TransitionStyle.vintagePrints)
            }
            .pickerStyle(.segmented)
```

This replaces the existing `Picker` block (currently lines 12-21 of `App/Views/TransitionsView.swift`). Note the `.slide` label changes from "Slide" to "Shifting Tiles" to match the style's actual behavior now that it's implemented.

- [ ] **Step 2: Verify the project builds**

Run: `xcodegen generate && xcodebuild -project TotallyTiles.xcodeproj -scheme TotallyTiles -configuration Debug build`
Expected: `** BUILD SUCCEEDED **`.

- [ ] **Step 3: Run the full Swift package test suite**

Run: `swift test`
Expected: all tests pass (should be 38 original + this plan's new tests, all green).

- [ ] **Step 4: Commit**

```bash
git add App/Views/TransitionsView.swift
git commit -m "feat: add Vintage Prints option to Transitions settings picker"
```

- [ ] **Step 5: Manual GUI verification checklist**

Launch the built app (or run it from Xcode) with a real photo collection configured, then for each of the 5 styles in Settings > Transitions:
1. Select the style.
2. Watch at least 2 swap cycles (wait for the swap interval) and confirm the tile visibly animates in the style's distinctive way (e.g. Ken Burns shows continuous slow pan/zoom between swaps; Vintage Prints shows a white-bordered, tilted print with the previous photo desaturated and peeking out; Shifting Tiles slides in from an edge; Blur Dissolve blurs mid-transition).
3. Toggle Pause (status bar menu) while Ken Burns is active and confirm the pan/zoom visibly freezes; Resume and confirm it continues smoothly rather than jumping.
4. Switch directly between two different styles (e.g. Vintage Prints -> Crossfade) without resizing the window, and confirm no leftover white border/tilt/blur lingers on the next swap.

This step has no automated command -- confirm each point with the user (who has the real hardware and photo library) before considering this plan complete, consistent with how every other manual-only behavior in this project (multi-monitor placement, the crossfade glitch) was verified live rather than just by build success.

---

## Summary of New Files

- `Sources/WallpaperEngineKit/Transitions/KenBurnsMath.swift`
- `Sources/WallpaperEngineKit/Transitions/VintagePrintsMath.swift`
- `Tests/WallpaperEngineKitTests/Transitions/KenBurnsMathTests.swift`
- `Tests/WallpaperEngineKitTests/Transitions/VintagePrintsMathTests.swift`
- `App/Transitions/TileLayers.swift`
- `App/Transitions/TileTransitionAnimator.swift`
- `App/Transitions/CrossfadeAnimator.swift`
- `App/Transitions/ShiftingTilesAnimator.swift`
- `App/Transitions/KenBurnsAnimator.swift`
- `App/Transitions/BlurDissolveAnimator.swift`
- `App/Transitions/VintagePrintsAnimator.swift`
- `App/Transitions/TileTransitionAnimatorFactory.swift`

## Summary of Modified Files

- `Sources/WallpaperEngineKit/Transitions/TransitionStyle.swift` (new case)
- `Sources/WallpaperEngineKit/Transitions/TimingSettings.swift` (new method)
- `Tests/WallpaperEngineKitTests/Transitions/TimingSettingsTests.swift` (updated case-count test)
- `App/TileView.swift` (full rewrite: delegates to animators)
- `App/DesktopWindowController.swift` (pause/resume wiring, new `swap()` argument)
- `App/Views/TransitionsView.swift` (5th picker segment)
