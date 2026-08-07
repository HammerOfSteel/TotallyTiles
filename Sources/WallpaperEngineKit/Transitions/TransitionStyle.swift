import Foundation

/// Global transition applied on every tile swap.
public enum TransitionStyle: String, Codable, CaseIterable {
    case crossfade
    case slide
    case kenBurns
    case blurDissolve
    case vintagePrints
}
