import Foundation

/// One print's position/size/tilt within a Vintage Prints scene, expressed
/// as fractions of the screen (0...1, origin top-left) so the same scene
/// renders identically regardless of monitor resolution.
public struct PrintPlacement: Equatable {
    public let centerXFraction: Double
    public let centerYFraction: Double
    public let widthFraction: Double
    public let rotationDegrees: Double
    /// Exactly one print per scene has `isFocal == true`: the full-color
    /// print on top that continuously zooms/twists. All others are
    /// desaturated, static background prints.
    public let isFocal: Bool

    public init(centerXFraction: Double, centerYFraction: Double, widthFraction: Double, rotationDegrees: Double, isFocal: Bool) {
        self.centerXFraction = centerXFraction
        self.centerYFraction = centerYFraction
        self.widthFraction = widthFraction
        self.rotationDegrees = rotationDegrees
        self.isFocal = isFocal
    }
}

/// One full scattered pile of prints: background prints first, followed by
/// exactly one focal print (so renderers can add sublayers in this order and
/// have the focal print naturally end up on top). `assetURLs` is a parallel
/// array to `prints` -- same count and order.
public struct VintagePrintsScene: Equatable {
    public let prints: [PrintPlacement]
    public let assetURLs: [URL]

    public init(prints: [PrintPlacement], assetURLs: [URL]) {
        self.prints = prints
        self.assetURLs = assetURLs
    }
}
