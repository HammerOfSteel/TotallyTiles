// App/VintagePrints/VintagePrintsSceneView.swift
import AppKit
import CoreImage
import WallpaperEngineKit

/// Full-screen view for Vintage Prints wallpaper mode. Renders a scattered
/// pile of desaturated white-bordered photo prints plus one full-color
/// focal print that continuously zooms/twists. `showScene` crossfades the
/// whole pile to a fresh one every time it's called.
final class VintagePrintsSceneView: NSView {
    /// Marks the focal print's CALayer within a scene container so
    /// pause/resume can find it without relying on sublayer ordering.
    private static let focalLayerName = "vintagePrintsFocalPrint"
    private static let focalAnimationKey = "vintagePrintsFocalIdle"
    private static let cameraAnimationKey = "vintagePrintsCameraMove"
    private static let printBorderInsetFraction: CGFloat = 0.06

    private var currentContainer: CALayer?
    private var nextContainer: CALayer?
    private var isPaused = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.black.cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Renders `scene` into a fresh container layer (with `images`, a
    /// parallel array to `scene.prints`/`scene.assetURLs` already decoded by
    /// the caller off the main thread) and crossfades to it from whatever's
    /// currently showing. `focalAnimationDuration` is how long the focal
    /// print's zoom/twist should take to reach its end keyframe -- callers
    /// pass the configured scene duration so the motion spans the whole
    /// dwell time.
    func showScene(_ scene: VintagePrintsScene, images: [CGImage], transitionDuration: TimeInterval, focalAnimationDuration: TimeInterval) {
        guard let rootLayer = layer, images.count == scene.prints.count else { return }

        let container = makeContainer(for: scene, images: images, focalAnimationDuration: focalAnimationDuration)
        container.opacity = 0
        rootLayer.addSublayer(container)
        nextContainer = container
        if isPaused {
            setFocalAnimationPaused(true, in: container)
            setLayerAnimationPaused(true, layer: container)
        }

        let previousContainer = currentContainer
        CATransaction.begin()
        CATransaction.setAnimationDuration(transitionDuration)
        CATransaction.setCompletionBlock { [weak self] in
            previousContainer?.removeFromSuperlayer()
            self?.currentContainer = container
            self?.nextContainer = nil
        }
        container.opacity = 1
        previousContainer?.opacity = 0
        CATransaction.commit()
    }

    /// Freezes or resumes the focal print's zoom/twist animation and the
    /// whole-scene camera drift in every live scene container (both the
    /// currently-showing one and, if a crossfade is mid-flight, the
    /// incoming one), mirroring the speed/timeOffset freeze technique
    /// `KenBurnsAnimator` uses.
    func setPaused(_ paused: Bool) {
        isPaused = paused
        [currentContainer, nextContainer].compactMap { $0 }.forEach {
            setFocalAnimationPaused(paused, in: $0)
            setLayerAnimationPaused(paused, layer: $0)
        }
    }

    private func setFocalAnimationPaused(_ paused: Bool, in container: CALayer) {
        guard let focalLayer = container.sublayers?.first(where: { $0.name == Self.focalLayerName }) else { return }
        setLayerAnimationPaused(paused, layer: focalLayer)
    }

    private func setLayerAnimationPaused(_ paused: Bool, layer: CALayer) {
        if paused {
            guard layer.speed != 0 else { return }
            let pausedTime = layer.convertTime(CACurrentMediaTime(), from: nil)
            layer.speed = 0
            layer.timeOffset = pausedTime
        } else {
            guard layer.speed == 0 else { return }
            let pausedTime = layer.timeOffset
            layer.speed = 1
            layer.timeOffset = 0
            layer.beginTime = 0
            let timeSincePause = layer.convertTime(CACurrentMediaTime(), from: nil) - pausedTime
            layer.beginTime = timeSincePause
        }
    }

    private func makeContainer(for scene: VintagePrintsScene, images: [CGImage], focalAnimationDuration: TimeInterval) -> CALayer {
        let container = CALayer()
        container.frame = bounds
        for (index, placement) in scene.prints.enumerated() {
            let printLayer = makePrintLayer(placement: placement, image: images[index], containerSize: bounds.size)
            container.addSublayer(printLayer)
            if placement.isFocal {
                printLayer.name = Self.focalLayerName
                beginFocalAnimation(on: printLayer, baseRotationDegrees: placement.rotationDegrees, duration: focalAnimationDuration)
            } else {
                printLayer.setAffineTransform(CGAffineTransform(rotationAngle: CGFloat(placement.rotationDegrees * .pi / 180)))
            }
        }
        beginCameraAnimation(on: container, duration: focalAnimationDuration)
        return container
    }

    /// Starts the whole-scene "camera" zoom/rotate drift on `container`
    /// itself (distinct from the focal print's own per-print animation),
    /// giving the impression of a camera slowly zooming and occasionally
    /// twisting over the pile for the scene's full dwell time.
    private func beginCameraAnimation(on container: CALayer, duration: TimeInterval) {
        let motion = VintagePrintsSceneComposer.randomCameraMotion()
        func transform(scale: CGFloat, rotationDegrees: Double) -> CATransform3D {
            let rotation = CATransform3DMakeRotation(CGFloat(rotationDegrees * .pi / 180), 0, 0, 1)
            let scaling = CATransform3DMakeScale(scale, scale, 1)
            return CATransform3DConcat(scaling, rotation)
        }
        let startTransform = transform(scale: motion.startScale, rotationDegrees: motion.startRotationDegrees)
        let endTransform = transform(scale: motion.endScale, rotationDegrees: motion.endRotationDegrees)

        container.transform = startTransform
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = NSValue(caTransform3D: startTransform)
        animation.toValue = NSValue(caTransform3D: endTransform)
        animation.duration = duration
        animation.fillMode = .forwards
        animation.isRemovedOnCompletion = false
        container.add(animation, forKey: Self.cameraAnimationKey)
    }

    /// Builds one white-bordered "print": a white background layer sized to
    /// `placement`, with the photo inset inside it (desaturated for
    /// background prints, full color for the focal one).
    private func makePrintLayer(placement: PrintPlacement, image: CGImage, containerSize: CGSize) -> CALayer {
        let width = containerSize.width * CGFloat(placement.widthFraction)
        let aspect = CGFloat(image.height) / CGFloat(image.width)
        let height = width * aspect
        let centerX = containerSize.width * CGFloat(placement.centerXFraction)
        // placement's Y fraction is top-down (0 = top of screen); CALayer
        // geometry here uses AppKit's bottom-left origin, so flip it.
        let centerY = containerSize.height - containerSize.height * CGFloat(placement.centerYFraction)

        let borderLayer = CALayer()
        borderLayer.backgroundColor = NSColor.white.cgColor
        borderLayer.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        borderLayer.position = CGPoint(x: centerX, y: centerY)
        borderLayer.shadowColor = NSColor.black.cgColor
        borderLayer.shadowOpacity = 0.35
        borderLayer.shadowRadius = 6
        borderLayer.shadowOffset = CGSize(width: 0, height: -3)

        let inset = min(width, height) * Self.printBorderInsetFraction
        let photoLayer = CALayer()
        photoLayer.contents = image
        photoLayer.contentsGravity = .resizeAspectFill
        photoLayer.frame = borderLayer.bounds.insetBy(dx: inset, dy: inset)
        photoLayer.masksToBounds = true
        if !placement.isFocal {
            photoLayer.filters = [CIFilter(name: "CIPhotoEffectMono")].compactMap { $0 }
        }
        borderLayer.addSublayer(photoLayer)

        return borderLayer
    }

    /// Starts the focal print's continuous zoom/twist: scale grows from 1.0
    /// to a random end scale, rotation drifts from its static placement
    /// tilt by a small random delta, both over `duration`.
    private func beginFocalAnimation(on printLayer: CALayer, baseRotationDegrees: Double, duration: TimeInterval) {
        let motion = VintagePrintsSceneComposer.randomFocalMotion()
        func transform(scale: CGFloat, rotationDegrees: Double) -> CATransform3D {
            let rotation = CATransform3DMakeRotation(CGFloat(rotationDegrees * .pi / 180), 0, 0, 1)
            let scaling = CATransform3DMakeScale(scale, scale, 1)
            return CATransform3DConcat(scaling, rotation)
        }
        let startTransform = transform(scale: 1.0, rotationDegrees: baseRotationDegrees)
        let endTransform = transform(scale: motion.endScale, rotationDegrees: baseRotationDegrees + motion.rotationDriftDegrees)

        printLayer.transform = startTransform
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = NSValue(caTransform3D: startTransform)
        animation.toValue = NSValue(caTransform3D: endTransform)
        animation.duration = duration
        animation.fillMode = .forwards
        animation.isRemovedOnCompletion = false
        printLayer.add(animation, forKey: Self.focalAnimationKey)
    }
}
