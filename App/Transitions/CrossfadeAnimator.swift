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
