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
