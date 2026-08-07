// App/TileView.swift
import AppKit
import WallpaperEngineKit

/// A single masonry tile. Owns the CALayers a `TileTransitionAnimator` draws
/// into (front/back/peek) and delegates the actual swap animation to
/// whichever animator the active `TransitionStyle` resolves to, via
/// `TileTransitionAnimatorFactory`.
final class TileView: NSView {
    private let frontLayer = CALayer()
    private let backLayer = CALayer()
    private let peekLayer = CALayer()
    private var pendingImage: CGImage?
    private var currentImage: CGImage?
    private var currentStyle: TransitionStyle?
    private var currentAnimator: TileTransitionAnimator = CrossfadeAnimator()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        peekLayer.contentsGravity = .resizeAspectFill
        backLayer.contentsGravity = .resizeAspectFill
        frontLayer.contentsGravity = .resizeAspectFill
        backLayer.opacity = 0
        peekLayer.opacity = 0
        // peekLayer is added first so it renders behind back/front, which
        // matches the layer stacking Vintage Prints relies on.
        layer?.addSublayer(peekLayer)
        layer?.addSublayer(backLayer)
        layer?.addSublayer(frontLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        // Full-bleed by default; animators that need a different frame
        // (Vintage Prints' inset border) re-apply their own frame on every
        // swap, so this default only matters right after a resize before
        // the next swap happens.
        frontLayer.frame = bounds
        backLayer.frame = bounds
        peekLayer.frame = bounds
    }

    /// Loads the image data off the main thread and stashes the decoded
    /// CGImage, reporting success/failure via completion. Does not touch
    /// any layer yet -- that happens in swap(to:style:duration:).
    func preload(url: URL, completion: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let image = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            DispatchQueue.main.async {
                self?.pendingImage = image
                completion(image != nil)
            }
        }
    }

    func swap(to url: URL, style: TransitionStyle, duration: TimeInterval, estimatedIdleDuration: TimeInterval) {
        guard let image = pendingImage else { return }
        pendingImage = nil

        if style != currentStyle {
            resetLayerAppearanceForStyleChange()
            currentAnimator = TileTransitionAnimatorFactory.makeAnimator(for: style)
            currentStyle = style
        }

        let oldImage = currentImage
        currentImage = image
        currentAnimator.beginTransition(tile: currentTileLayers(), from: oldImage, to: image, duration: duration) { [weak self] in
            guard let self else { return }
            self.currentAnimator.beginIdleAnimation(tile: self.currentTileLayers(), estimatedDuration: estimatedIdleDuration)
        }
    }

    /// Freezes or resumes the active style's idle animation (a no-op for
    /// every style except Ken Burns). Called by `DesktopWindowController`
    /// alongside pausing/resuming the swap scheduler.
    func setIdleAnimationPaused(_ paused: Bool) {
        let tile = currentTileLayers()
        if paused {
            currentAnimator.pauseIdleAnimation(tile: tile)
        } else {
            currentAnimator.resumeIdleAnimation(tile: tile)
        }
    }

    /// Clears any previous style's layer customization (Vintage Prints'
    /// white border/inset/rotation, Ken Burns' idle pan/zoom transform, Blur
    /// Dissolve's filters) so a newly-selected style starts from a clean,
    /// full-bleed state instead of inheriting stale appearance.
    private func resetLayerAppearanceForStyleChange() {
        currentAnimator.pauseIdleAnimation(tile: currentTileLayers())
        frontLayer.removeAllAnimations()
        backLayer.removeAllAnimations()
        // Unconditionally restore normal CALayer timing. Ken Burns'
        // pauseIdleAnimation may have left speed/timeOffset/beginTime in a
        // frozen state; if we're switching away from it while paused, its
        // own resumeIdleAnimation never runs, so the next animator's
        // animations on this layer would otherwise never visibly play.
        frontLayer.speed = 1
        frontLayer.timeOffset = 0
        frontLayer.beginTime = 0
        backLayer.speed = 1
        backLayer.timeOffset = 0
        backLayer.beginTime = 0
        frontLayer.transform = CATransform3DIdentity
        backLayer.transform = CATransform3DIdentity
        frontLayer.setAffineTransform(.identity)
        backLayer.setAffineTransform(.identity)
        frontLayer.filters = nil
        backLayer.filters = nil
        peekLayer.opacity = 0
        peekLayer.filters = nil
        layer?.backgroundColor = nil
        frontLayer.frame = bounds
        backLayer.frame = bounds
        peekLayer.frame = bounds
    }

    private func currentTileLayers() -> TileLayers {
        TileLayers(
            containerLayer: layer ?? CALayer(),
            frontLayer: frontLayer,
            backLayer: backLayer,
            peekLayer: peekLayer,
            bounds: bounds
        )
    }
}
