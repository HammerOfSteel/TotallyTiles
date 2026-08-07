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
