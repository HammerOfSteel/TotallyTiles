import AppKit

/// Bundles the CALayers a `TileTransitionAnimator` is allowed to touch, so
/// animators don't need a reference to the whole `TileView`.
///
/// - `containerLayer` is the TileView's own backing layer, used for
///   whole-tile styling (e.g. Vintage Prints' white print border/background).
/// - `frontLayer` holds the currently-visible photo.
/// - `backLayer` holds the incoming photo during a transition.
/// - `peekLayer` sits behind both, used by styles that show a partial glimpse
///   of a previous photo (Vintage Prints); unused (opacity 0) by every other
///   style.
/// - `bounds` is the tile's current size in points, used by animators that
///   compute offsets/insets relative to tile size (e.g. Shifting Tiles'
///   slide distance, Vintage Prints' peek offset).
struct TileLayers {
    let containerLayer: CALayer
    let frontLayer: CALayer
    let backLayer: CALayer
    let peekLayer: CALayer
    let bounds: CGRect
}
