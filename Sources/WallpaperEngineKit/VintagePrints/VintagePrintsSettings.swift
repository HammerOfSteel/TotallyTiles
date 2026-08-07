import Foundation

/// User-configurable timing for Vintage Prints wallpaper mode. Every other
/// tuning value (print counts, tilt ranges, zoom range, crossfade duration)
/// is a fixed constant in `VintagePrintsSceneComposer`/the App target's
/// scene rendering code, not user-facing.
public struct VintagePrintsSettings: Codable, Equatable {
    /// How long one scene (a pile of prints + its focal photo) stays on
    /// screen before the whole scene crossfades to a fresh pile.
    public var sceneDurationSeconds: Double

    public init(sceneDurationSeconds: Double) {
        self.sceneDurationSeconds = sceneDurationSeconds
    }

    public static let `default` = VintagePrintsSettings(sceneDurationSeconds: 15.0)
}
