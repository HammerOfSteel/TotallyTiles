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
