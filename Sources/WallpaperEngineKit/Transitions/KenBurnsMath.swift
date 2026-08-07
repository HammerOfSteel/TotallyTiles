import CoreGraphics

/// Pure-math helpers for the Ken Burns transition style: computing a random
/// pan/zoom keyframe pair with no CALayer/AppKit dependency, so it can be
/// unit tested without a windowing system. The App target's `KenBurnsAnimator`
/// converts the returned fractions into an actual `CATransform3D`.
public enum KenBurnsMath {
    public struct PanZoomKeyframe: Equatable {
        public let startScale: CGFloat
        public let endScale: CGFloat
        /// Pan offsets are fractions of the tile's size (e.g. 0.03 = 3% of
        /// width/height), so callers multiply by the tile's actual bounds
        /// to get a point offset.
        public let startOffsetFraction: CGVector
        public let endOffsetFraction: CGVector
    }

    /// Subtle 0%-12% zoom range, matching the design spec's "scale range
    /// ~1.0-1.12" mechanics description.
    public static let defaultScaleRange: ClosedRange<CGFloat> = 1.0...1.12
    /// Max pan distance as a fraction of tile size, in either axis.
    public static let defaultMaxPanFraction: CGFloat = 0.06

    /// Produces a random start/end scale + pan pair within the given bounds.
    /// Start and end are independently randomized so every swap looks
    /// different. `scaleRange` and `maxPanFraction` are parameters (rather
    /// than hardcoded) so tests can exercise tight/trivial ranges.
    public static func randomPanZoom(
        scaleRange: ClosedRange<CGFloat> = defaultScaleRange,
        maxPanFraction: CGFloat = defaultMaxPanFraction
    ) -> PanZoomKeyframe {
        func randomOffset() -> CGVector {
            CGVector(
                dx: CGFloat.random(in: -maxPanFraction...maxPanFraction),
                dy: CGFloat.random(in: -maxPanFraction...maxPanFraction)
            )
        }
        return PanZoomKeyframe(
            startScale: CGFloat.random(in: scaleRange),
            endScale: CGFloat.random(in: scaleRange),
            startOffsetFraction: randomOffset(),
            endOffsetFraction: randomOffset()
        )
    }
}
