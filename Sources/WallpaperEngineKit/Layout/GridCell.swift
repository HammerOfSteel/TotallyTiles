import Foundation

/// A single tile's position and size expressed as fractions (0...1) of the
/// containing screen, with origin at the top-left corner. Fractional units
/// keep presets resolution-independent across arbitrary monitor sizes.
public struct GridCell: Equatable, Codable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}
