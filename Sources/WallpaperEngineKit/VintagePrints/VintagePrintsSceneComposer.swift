// Sources/WallpaperEngineKit/VintagePrints/VintagePrintsSceneComposer.swift
import Foundation
import CoreGraphics

/// Pure logic for composing one Vintage Prints scene: which photos to use
/// and where to scatter them, plus the focal print's zoom/twist motion. No
/// AppKit/CALayer dependency, fully unit testable. All ranges here are
/// fixed constants (not user-facing settings) per the design spec.
public enum VintagePrintsSceneComposer {
    public static let backgroundCountRange: ClosedRange<Int> = 10...16
    /// Allows slight off-edge bleed, like a spilled pile of prints.
    public static let backgroundCenterRange: ClosedRange<Double> = -0.08...1.08
    public static let backgroundWidthFractionRange: ClosedRange<Double> = 0.22...0.34
    public static let backgroundRotationRangeDegrees: ClosedRange<Double> = -15...15

    public static let focalCenterRange: ClosedRange<Double> = 0.35...0.65
    public static let focalWidthFractionRange: ClosedRange<Double> = 0.34...0.48
    public static let focalRotationRangeDegrees: ClosedRange<Double> = -6...6

    public static let focalEndScaleRange: ClosedRange<CGFloat> = 1.04...1.12
    public static let focalRotationDriftRangeDegrees: ClosedRange<Double> = -4...4

    /// The whole scene's slow "camera" zoom in/out, like a photographer
    /// panning over a pile of prints -- applied to the entire scene
    /// container, distinct from the focal print's own zoom/twist.
    public static let cameraZoomedScaleRange: ClosedRange<CGFloat> = 1.06...1.16
    /// Small chance of also drifting slightly during the zoom ("sometimes
    /// slowly rotate"); a range straddling zero means it's often barely
    /// perceptible and occasionally more noticeable, rather than every
    /// scene always visibly rotating.
    public static let cameraRotationDriftRangeDegrees: ClosedRange<Double> = -3...3

    /// Composes one scene from `assetPool` (every currently-available photo
    /// URL). Picks a random number of distinct background photos (capped to
    /// what the pool can support) plus one more distinct photo for the
    /// focal print. Returns an empty scene if `assetPool` has fewer than 2
    /// photos (not enough for a background print + a focal print).
    public static func makeScene(assetPool: [URL]) -> VintagePrintsScene {
        guard assetPool.count >= 2 else {
            return VintagePrintsScene(prints: [], assetURLs: [])
        }

        let backgroundCount = min(Int.random(in: backgroundCountRange), assetPool.count - 1)
        let shuffled = assetPool.shuffled()
        let backgroundURLs = Array(shuffled.prefix(backgroundCount))
        let focalURL = shuffled[backgroundCount]

        var prints: [PrintPlacement] = backgroundURLs.map { _ in
            PrintPlacement(
                centerXFraction: Double.random(in: backgroundCenterRange),
                centerYFraction: Double.random(in: backgroundCenterRange),
                widthFraction: Double.random(in: backgroundWidthFractionRange),
                rotationDegrees: Double.random(in: backgroundRotationRangeDegrees),
                isFocal: false
            )
        }
        prints.append(PrintPlacement(
            centerXFraction: Double.random(in: focalCenterRange),
            centerYFraction: Double.random(in: focalCenterRange),
            widthFraction: Double.random(in: focalWidthFractionRange),
            rotationDegrees: Double.random(in: focalRotationRangeDegrees),
            isFocal: true
        ))

        return VintagePrintsScene(prints: prints, assetURLs: backgroundURLs + [focalURL])
    }

    public struct FocalMotionKeyframe: Equatable {
        /// The focal print's photo layer scales from 1.0 up to this value
        /// over the scene's dwell time.
        public let endScale: CGFloat
        /// Added to the focal print's static `rotationDegrees` over the same
        /// duration, for a subtle continuous "twist".
        public let rotationDriftDegrees: Double
    }

    /// A random zoom/twist keyframe for the focal print's continuous idle
    /// animation while its scene is on screen.
    public static func randomFocalMotion() -> FocalMotionKeyframe {
        FocalMotionKeyframe(
            endScale: CGFloat.random(in: focalEndScaleRange),
            rotationDriftDegrees: Double.random(in: focalRotationDriftRangeDegrees)
        )
    }

    /// The whole scene container's slow zoom/rotate "camera" move, spanning
    /// the full scene dwell time: a coin flip decides whether the camera
    /// zooms in (1.0 -> zoomed) or out (zoomed -> 1.0), plus a small
    /// rotation drift that's often subtle since its range straddles zero.
    public struct SceneCameraMotion: Equatable {
        public let startScale: CGFloat
        public let endScale: CGFloat
        public let startRotationDegrees: Double
        public let endRotationDegrees: Double

        public init(startScale: CGFloat, endScale: CGFloat, startRotationDegrees: Double, endRotationDegrees: Double) {
            self.startScale = startScale
            self.endScale = endScale
            self.startRotationDegrees = startRotationDegrees
            self.endRotationDegrees = endRotationDegrees
        }
    }

    public static func randomCameraMotion() -> SceneCameraMotion {
        let zoomedScale = CGFloat.random(in: cameraZoomedScaleRange)
        let zoomingIn = Bool.random()
        let rotationDrift = Double.random(in: cameraRotationDriftRangeDegrees)
        return SceneCameraMotion(
            startScale: zoomingIn ? 1.0 : zoomedScale,
            endScale: zoomingIn ? zoomedScale : 1.0,
            startRotationDegrees: 0,
            endRotationDegrees: rotationDrift
        )
    }
}
