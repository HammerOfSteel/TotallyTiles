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
