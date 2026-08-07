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
