// App/TileView.swift
import AppKit
import WallpaperEngineKit

/// A single masonry tile: two image-backed CALayers (front/back). Swapping
/// promotes the back layer to front via an opacity crossfade, mirroring the
/// reference implementation's front/back swap technique.
final class TileView: NSView {
    private let frontLayer = CALayer()
    private let backLayer = CALayer()
    private var pendingImage: CGImage?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        backLayer.contentsGravity = .resizeAspectFill
        frontLayer.contentsGravity = .resizeAspectFill
        backLayer.opacity = 0
        layer?.addSublayer(backLayer)
        layer?.addSublayer(frontLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        frontLayer.frame = bounds
        backLayer.frame = bounds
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

    func swap(to url: URL, style: TransitionStyle, duration: TimeInterval) {
        guard let image = pendingImage else { return }
        pendingImage = nil
        backLayer.contents = image
        backLayer.opacity = 0

        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setCompletionBlock { [weak self] in
            guard let self else { return }
            // Promote back->front with implicit animations disabled: these
            // values are already visually correct (backLayer is at opacity 1,
            // frontLayer at opacity 0) from the crossfade that just finished,
            // so re-applying them under a default (animated) transaction
            // would replay a second, unwanted ease animation and glitch.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.frontLayer.contents = image
            self.frontLayer.opacity = 1
            self.backLayer.opacity = 0
            CATransaction.commit()
        }
        backLayer.opacity = 1
        frontLayer.opacity = 0
        CATransaction.commit()
    }
}
