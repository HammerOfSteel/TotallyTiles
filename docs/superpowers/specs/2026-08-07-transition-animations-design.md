# Transition Animations — Design Spec

## Context

TotallyTiles already defines a `TransitionStyle` enum (`crossfade`, `slide`,
`kenBurns`, `blurDissolve`) and a Settings > Transitions picker exposing all
four, but only `crossfade` is actually implemented — `TileView.swap(to:style:duration:)`
ignores the `style` parameter entirely and always performs a plain opacity
crossfade. This spec implements the remaining styles for real, plus adds a
new style modeled on macOS's classic "Vintage Prints" screensaver, so the
Settings picker's options all do something distinct.

Scope for this round: 5 total transition styles. Later screensaver-inspired
styles (Drift, Origami, Photo Wall, etc.) are explicitly out of scope and can
follow the same architecture in a future round.

## Goals

- Each of the 5 `TransitionStyle` cases produces a visually distinct,
  polished animation when a tile's photo changes.
- The transition style remains a single global setting applied to every
  tile (unchanged from today's model — no per-tile randomization in this
  round).
- Style-specific look is achieved with sensible fixed constants, not new
  user-facing sliders. The existing Timing sliders (swap interval, fade
  duration, stagger, speed multiplier) continue to apply uniformly across
  whichever style is active.
- Continuously-animating styles (Ken Burns) correctly respect the existing
  pause-on-battery / pause-when-not-visible behavior.
- Adding a 6th style later requires only one new file + one enum case, no
  changes to existing styles.

## Architecture

Introduce a small protocol, `TileTransitionAnimator`, with one required
method and two optional (default no-op) hooks for continuously-animating
styles:

```swift
protocol TileTransitionAnimator {
    /// Perform the transition itself: `from` (old image, currently on
    /// frontLayer) to `to` (new image, currently on backLayer). Must call
    /// `completion` once the promote-to-front step is safe (mirrors today's
    /// CATransaction completion-block pattern, including the
    /// setDisableActions(true) fix already in place for the glitch found
    /// during manual testing).
    func beginTransition(
        tile: TileLayers,
        from oldImage: CGImage?,
        to newImage: CGImage,
        duration: TimeInterval,
        completion: @escaping () -> Void
    )

    /// Called once, right after `beginTransition`'s completion fires, for
    /// styles that keep animating while the photo is on screen (Ken Burns).
    /// Default: no-op.
    func beginIdleAnimation(tile: TileLayers, estimatedDuration: TimeInterval)

    /// Freeze/resume any idle animation in place. Default: no-op (only
    /// Ken Burns overrides these).
    func pauseIdleAnimation(tile: TileLayers)
    func resumeIdleAnimation(tile: TileLayers)
}
```

`TileLayers` is a small struct/wrapper bundling the layers an animator is
allowed to touch (`frontLayer`, `backLayer`, `peekLayer`, `containerLayer`)
so animators don't need a reference to the whole `TileView`.

`TileView` shrinks to: owning the layers, loading images (unchanged), and
holding `currentAnimator: TileTransitionAnimator` (resolved from
`TransitionStyle` via a small factory function). `swap()` and the new
pause/resume methods simply delegate.

Each style lives in its own file under `App/Transitions/`:
`CrossfadeAnimator.swift`, `ShiftingTilesAnimator.swift`,
`KenBurnsAnimator.swift`, `BlurDissolveAnimator.swift`,
`VintagePrintsAnimator.swift`.

## Style Mechanics

**Crossfade** (refactor of existing code, behavior unchanged): opacity fade
between back/front layers over `duration`, promote-to-front with implicit
actions disabled (preserves the fix already shipped).

**Shifting Tiles** (`.slide`): the new image (backLayer) starts offset by
the tile's full width or height in a randomly chosen direction (up/down/
left/right); both layers' `position` animate together by that same delta
over `duration`, so the new photo slides in while the old one slides out
the opposite edge. Direction is randomized per swap for variety.

**Ken Burns** (`.kenBurns`): swap itself is a quick crossfade (short,
fixed fraction of `duration`). Once complete, `beginIdleAnimation` starts a
continuous `CABasicAnimation` on the front layer's `transform`, animating
from a random slight pan/zoom starting state to a random ending state
(scale range ~1.0–1.12, subtle position drift), `fillMode = .forwards`,
`isRemovedOnCompletion = false`. Duration uses `estimatedDuration`
(the configured max swap interval) as a safe upper bound — if the next
swap arrives sooner, the animation is simply interrupted (no glitch,
since it's a smooth incremental drift); if later, it holds at its final
state, which still looks natural.

**Blur Dissolve** (`.blurDissolve`): same opacity crossfade as Crossfade,
plus a `CIGaussianBlur` filter attached to the transitioning layers with
`inputRadius` animated 0 → peak (~10) → 0 across the same `duration`,
removed after completion.

**Vintage Prints** (new `.vintagePrints` case): each tile gets a white
polaroid-style border (a background/border on the container layer with the
photo layer inset within it). This border/inset is only applied while
Vintage Prints is the active style — switching away restores the other
styles' full-bleed layout. On swap: the new photo appears on
`frontLayer` at a small random rotation (±6°) in full color. The
previously-front photo moves to `peekLayer`: desaturated (`CIPhotoEffectMono`
or `CIColorControls` saturation → 0) and translated slightly
down-and-right so it peeks out from behind the new print. Stack depth is
capped at 2 (current + one peeking) — whatever was previously in
`peekLayer` is simply discarded, not accumulated, since these are small
wallpaper tiles rather than a full-screen screensaver.

## Pause / Resume Integration

`DesktopWindowController.setPaused(_:)` currently only stops/starts
`TileScheduler`'s swap timers. Ken Burns' continuous animation runs on Core
Animation's own clock and would keep animating through a pause otherwise.
`setPaused(_:)` will additionally call `pauseIdleAnimation()` /
`resumeIdleAnimation()` on every `TileView` across all screens, using the
standard CALayer `speed`/`timeOffset` freeze technique. This is a no-op for
every style except Ken Burns.

## Settings UI

`TransitionsView`'s segmented picker gains a 5th segment, "Vintage Prints".
No new sliders. Existing Timing sliders (swap interval, fade duration,
stagger, speed multiplier) remain the only tunable knobs and apply
uniformly regardless of which style is active.

## Testing

Following the precedent already set for `TileView` (which is AppKit/CALayer-
heavy and verified via code review + manual GUI testing rather than
headless XCTest): the actual Core Animation visual behavior for all 5
animators will be verified manually, the same way the crossfade glitch and
multi-monitor fixes were verified live in this session. Pure-math helper
functions with no AppKit dependency (e.g. computing a random tilt angle
within a bounded range, computing Ken Burns' start/end transform given a
scale range) will be extracted into small testable functions and covered
with unit tests where practical.

## Out of Scope

- Per-tile or per-swap randomization across multiple enabled styles.
- New user-facing sliders for style-specific tuning.
- Additional screensaver-inspired styles beyond this set of 5 (Drift,
  Origami, Photo Wall, Sliding Panels, Kaleidoscope, etc.) — can follow the
  same `TileTransitionAnimator` architecture in a future round.
- Whole-layout reconfiguration animations (tiles moving/resizing over
  time) — this round is scoped to per-tile photo-swap animations only.
