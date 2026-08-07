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
