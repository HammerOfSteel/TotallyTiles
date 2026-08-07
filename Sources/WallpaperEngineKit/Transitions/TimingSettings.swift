import Foundation

/// Tunable timing for tile swaps, mirroring the reference implementation's
/// SWAP_MIN_MS/SWAP_MAX_MS/FADE_MS/STAGGER_MS jitter constants (in seconds
/// here, and user-adjustable via Settings -> Transitions).
public struct TimingSettings: Codable, Equatable {
    public var swapIntervalMinSeconds: Double
    public var swapIntervalMaxSeconds: Double
    public var fadeDurationSeconds: Double
    public var initialStaggerSeconds: Double
    public var animationSpeedMultiplier: Double

    public init(
        swapIntervalMinSeconds: Double,
        swapIntervalMaxSeconds: Double,
        fadeDurationSeconds: Double,
        initialStaggerSeconds: Double,
        animationSpeedMultiplier: Double
    ) {
        self.swapIntervalMinSeconds = swapIntervalMinSeconds
        self.swapIntervalMaxSeconds = swapIntervalMaxSeconds
        self.fadeDurationSeconds = fadeDurationSeconds
        self.initialStaggerSeconds = initialStaggerSeconds
        self.animationSpeedMultiplier = animationSpeedMultiplier
    }

    public static let `default` = TimingSettings(
        swapIntervalMinSeconds: 7.0,
        swapIntervalMaxSeconds: 14.0,
        fadeDurationSeconds: 1.4,
        initialStaggerSeconds: 1.3,
        animationSpeedMultiplier: 1.0
    )

    /// Fade duration after applying the global speed multiplier (higher
    /// multiplier = faster animations = shorter duration).
    public func effectiveFadeDuration() -> Double {
        fadeDurationSeconds / animationSpeedMultiplier
    }

    /// A random interval within [min, max], scaled by the speed multiplier.
    public func randomizedSwapInterval() -> Double {
        let raw = Double.random(in: swapIntervalMinSeconds...swapIntervalMaxSeconds)
        return raw / animationSpeedMultiplier
    }

    /// The configured max swap interval after applying the global speed
    /// multiplier. Used as a safe upper-bound duration for continuously-
    /// animating transition styles (Ken Burns) so their idle animation
    /// covers at least as long as a tile is likely to sit before its next
    /// swap.
    public func effectiveMaxSwapInterval() -> Double {
        swapIntervalMaxSeconds / animationSpeedMultiplier
    }
}
