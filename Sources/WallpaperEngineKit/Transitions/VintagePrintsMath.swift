import CoreGraphics

/// Pure-math helpers for the Vintage Prints transition style, modeled on
/// macOS's classic "Vintage Prints" screensaver: a new full-color print
/// dropped at a slight random tilt, with the previous print desaturated and
/// peeking out from behind it.
public enum VintagePrintsMath {
    /// Random tilt range applied to the newly-revealed print, in degrees.
    public static let defaultTiltRangeDegrees: ClosedRange<Double> = -6...6

    /// A random tilt angle in degrees within the given range.
    public static func randomTiltDegrees(range: ClosedRange<Double> = defaultTiltRangeDegrees) -> Double {
        Double.random(in: range)
    }

    /// Fraction of tile size the previous (now-desaturated) print is nudged
    /// down-and-right so it's visible peeking out from behind the new print.
    public static let defaultPeekOffsetFraction: CGFloat = 0.08

    /// The peek offset in points for a tile of the given size. Negative `y`
    /// moves the layer down in AppKit/CALayer's y-up coordinate space.
    public static func peekOffset(tileSize: CGSize, fraction: CGFloat = defaultPeekOffsetFraction) -> CGPoint {
        CGPoint(x: tileSize.width * fraction, y: -tileSize.height * fraction)
    }
}
