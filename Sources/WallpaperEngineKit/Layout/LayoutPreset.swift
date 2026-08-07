import Foundation

/// A named, declarative arrangement of tiles. Cells are fractional so the
/// same preset renders correctly on any screen resolution.
public struct LayoutPreset: Equatable, Codable, Identifiable {
    public let id: String
    public let name: String
    public let cells: [GridCell]

    public init(id: String, name: String, cells: [GridCell]) {
        self.id = id
        self.name = name
        self.cells = cells
    }
}
