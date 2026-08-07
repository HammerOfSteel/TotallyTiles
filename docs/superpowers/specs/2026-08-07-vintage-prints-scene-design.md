# Vintage Prints scene mode — design spec

## Background

A `Vintage Prints` `TransitionStyle` was previously built as one of five
per-tile masonry transition animators (see
`docs/superpowers/specs/2026-08-07-transition-animations-design.md` and its
implementation plan). After seeing it running, the user clarified that this
doesn't match what they actually meant: they want to recreate macOS's actual
built-in "Vintage Prints" screen saver (Big Sur onward) — a full-screen scene
showing a scattered pile of desaturated photo prints with one print on top
in full color, slowly zooming/twisting, periodically crossfading as a whole
scene to a fresh pile. That is a fundamentally different rendering model
from "one masonry tile's photo swap," so this spec replaces the per-tile
Vintage Prints animator with a new, independent top-level wallpaper mode.

## Goals

- A new `Wallpaper Mode` choice: `Masonry Grid` (the existing tile system,
  unchanged) or `Vintage Prints` (this new full-screen scene mode).
- Vintage Prints shows 5–8 scattered, tilted, white-bordered, desaturated
  photo prints in the background, plus one larger, more central, full-color
  print on top that continuously does a slow zoom + slight rotation drift.
- After a configurable "scene duration," the whole scene (every print, the
  focal photo included) crossfades as a set to an entirely new pile with
  freshly chosen photos and a freshly randomized arrangement.
- Consistent across multiple monitors: every screen mirrors the identical
  scene (same photos, same placements), matching how masonry mode already
  mirrors across screens.
- Respects existing pause behavior (battery / not visible): the focal
  photo's zoom/twist freezes and the scene-swap timer stops, exactly like
  Ken Burns' existing pause/resume.

## Non-goals

- No per-print user-facing controls beyond the Wallpaper Mode switch and one
  scene-duration slider. Placement randomization, print counts, border
  style, crossfade duration, and zoom/twist intensity are fixed constants,
  consistent with the project's established preference (from the prior
  transition-animations design) for fixed constants over proliferating
  sliders.
- No independent per-monitor scenes (deferred; out of scope here).
- No changes to the Masonry Grid mode's existing 5 `TransitionStyle`
  animators (Crossfade, Shifting Tiles, Ken Burns, Blur Dissolve) — only the
  `.vintagePrints` case and its per-tile animator are removed, since that
  functionality is superseded entirely by this feature.

## Architecture

### 1. Removing the per-tile Vintage Prints animator

Clean removal of everything added for the per-tile version:
- Delete `App/Transitions/VintagePrintsAnimator.swift`.
- Delete `Sources/WallpaperEngineKit/Transitions/VintagePrintsMath.swift` and
  its test file `Tests/WallpaperEngineKitTests/Transitions/VintagePrintsMathTests.swift`.
- Remove `.vintagePrints` from `TransitionStyle` (back to 4 cases:
  crossfade, slide, kenBurns, blurDissolve) and its factory case in
  `TileTransitionAnimatorFactory`.
- Remove the "Vintage Prints" segment from `TransitionsView`'s picker.
- Update `TimingSettingsTests`' case-count assertion back to 4.

### 2. `WallpaperMode`

A new small enum in `WallpaperEngineKit`:

```swift
public enum WallpaperMode: String, Codable, CaseIterable {
    case masonryGrid
    case vintagePrints
}
```

Added to `PersistedSettings` as `public var wallpaperMode: WallpaperMode`,
defaulting to `.masonryGrid` in `PersistedSettings.default` so existing
installs are unaffected.

### 3. `VintagePrintsSettings`

A new settings struct (mirrors `TimingSettings`'s style) holding the one
user-facing control:

```swift
public struct VintagePrintsSettings: Codable, Equatable {
    public var sceneDurationSeconds: Double

    public static let `default` = VintagePrintsSettings(sceneDurationSeconds: 15.0)
}
```

Added to `PersistedSettings` as `public var vintagePrints: VintagePrintsSettings`.
Range in the UI: 5–60 seconds.

### 4. Scene composition (`VintagePrintsSceneComposer`, pure logic)

Lives in `Sources/WallpaperEngineKit/VintagePrints/` (new group), fully unit
testable with no AppKit/CALayer dependency, following the project's existing
bounds-check-style testing convention (200-iteration loops).

```swift
public struct PrintPlacement: Equatable {
    public let center: CGPoint      // fractional 0...1 of screen bounds
    public let widthFraction: Double
    public let rotationDegrees: Double
    public let isFocal: Bool
}

public struct VintagePrintsScene: Equatable {
    public let prints: [PrintPlacement]  // backgrounds first, focal last (drawn on top)
    public let assetURLs: [URL]          // parallel array, same order as prints
}

public enum VintagePrintsSceneComposer {
    /// Picks 5-8 distinct random assets (falling back to reuse only if the
    /// pool has fewer photos available) for the background pile, plus one
    /// more distinct asset for the focal photo, and computes a randomized
    /// scattered layout.
    public static func makeScene(assetPool: [URL]) -> VintagePrintsScene
}
```

Placement rules (fixed constants, not configurable):
- Background print count: random 5...8 (or `min(count, assetPool.count - 1)`
  if the pool is smaller).
- Background center: random within roughly -0.05...1.05 of each axis (allows
  slight off-edge bleed, like a spilled pile), width fraction random in
  0.16...0.26 of screen width.
- Background rotation: random -15°...15°.
- Focal center: random within a smaller central band (e.g. 0.35...0.65 of
  each axis) so it reads as "on top and centered," width fraction random in
  0.30...0.42, rotation -6°...6° (gentler than background prints).
- Photo selection avoids duplicate URLs within one scene when the pool has
  enough distinct assets.

### 5. Rendering (`VintagePrintsSceneView`, App target)

An `NSView` subclass, one instantiated per screen in Vintage Prints mode.
Owns two "scene container" `CALayer`s (current/next) for whole-scene
crossfading, mirroring `TileView`'s existing front/back promote pattern:

- Each `PrintPlacement` renders as one small layer group: a white
  `CALayer` (the "print border," slightly larger than the photo) with a
  photo-content sublayer inset inside it. Background prints get
  `filters = [CIFilter(name: "CIPhotoEffectMono")]`; the focal print has no
  filter (full color).
- The focal print's layer gets a continuous `CABasicAnimation` on
  `transform` (slow scale-up, e.g. 1.0 → 1.08) composed with a slight
  rotation drift, using `estimatedDuration` derived from the scene duration
  the same way `KenBurnsAnimator` derives its idle-animation duration from
  `TimingSettings.effectiveMaxSwapInterval()` — here from
  `VintagePrintsSettings.sceneDurationSeconds` directly, since the scene
  timer itself is the natural duration bound.
- Pause/resume: the focal print's animation layer supports the same
  `speed`/`timeOffset` freeze-resume technique already proven in
  `KenBurnsAnimator`.
- On scene-duration elapse, a new `VintagePrintsScene` is composed and
  rendered into the "next" container (starting each print already correctly
  placed/styled/rotated, focal print already animating), then the current
  and next containers crossfade opacity over a short fixed duration (e.g.
  1.5s), and containers swap roles — mirroring `TileView.swap()`'s existing
  promote-to-front completion-block pattern (disable implicit actions on the
  promote step, clean up the old container's layers/filters/animations
  afterward).

### 6. `DesktopWindowController` integration

`rebuildWindows()` branches on `settingsStore.settings.wallpaperMode`:
- `.masonryGrid`: existing behavior, unchanged.
- `.vintagePrints`: build one `VintagePrintsSceneView` (full-screen frame)
  per `NSScreen`, all showing the same `VintagePrintsScene` (composed once
  per swap and pushed identically to every screen's view, consistent with
  masonry's existing mirroring behavior). A dedicated scene-swap timer
  (owned by `DesktopWindowController`, analogous to `TileScheduler` but
  simpler — one shared timer, not per-tile) fires every
  `vintagePrints.sceneDurationSeconds` and triggers the next scene compose +
  crossfade across all screens.
- `setPaused(_:)` extends to also pause/resume the Vintage Prints scene
  timer and each `VintagePrintsSceneView`'s focal-print animation when in
  that mode.
- Photo source: reuses the existing active collection's `ImagePool`, exactly
  as masonry mode does — no separate photo source/config needed.

### 7. Settings UI

- `LayoutView` gains a `Wallpaper Mode` segmented `Picker` at the top
  (`Masonry Grid` / `Vintage Prints`).
  - When `.masonryGrid`, the existing layout-preset picker/content shows
    exactly as today.
  - When `.vintagePrints`, that picker is replaced with a single "Scene
    Duration" slider bound to `vintagePrints.sceneDurationSeconds` (5–60s
    range).
- `TransitionsView` is unchanged. It only applies to Masonry Grid mode, and
  is simply inert while Vintage Prints mode is active. Adding a "this only
  applies to Masonry Grid" hint there is a nice-to-have, not required for
  this spec.

## Testing

- `VintagePrintsSceneComposer` gets full unit test coverage (bounds-check
  style, 200-iteration loops matching existing convention): verify
  background/focal counts, rotation ranges, center-position ranges,
  width-fraction ranges, and no-duplicate-URL behavior when the pool is
  large enough.
- `VintagePrintsSettings` default value test (mirroring `TimingSettings`'
  existing pattern).
- App-target rendering/animation code (CALayer-based) is verified the same
  way the rest of the App target is: `xcodebuild` build success plus manual
  GUI verification at the end (no CALayer unit tests exist elsewhere in this
  codebase either).

## Manual verification checklist (end of implementation)

1. Switch Wallpaper Mode to Vintage Prints; confirm a scattered pile of
   desaturated white-bordered prints appears with one color print on top.
2. Watch the focal print for at least one full scene duration; confirm it
   slowly zooms/twists, then the whole scene crossfades to an entirely new
   pile of different photos/placements.
3. Toggle Pause (status bar menu) while a scene is active; confirm the focal
   print's zoom freezes and the scene stops swapping; Resume and confirm it
   continues smoothly.
4. Confirm on a dual-monitor setup that both screens show the identical
   scene (same photos, same placements) at all times.
5. Switch back to Masonry Grid mode and confirm the existing tile system
   still works exactly as before (regression check on this spec's removal
   of the per-tile Vintage Prints animator).
