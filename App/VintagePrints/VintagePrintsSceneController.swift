// App/VintagePrints/VintagePrintsSceneController.swift
import AppKit
import WallpaperEngineKit

/// Owns the scene-swap timer and image decoding for Vintage Prints mode,
/// composing one `VintagePrintsScene` at a time and pushing it identically
/// to every screen's `VintagePrintsSceneView` so all monitors mirror the
/// same pile of prints.
final class VintagePrintsSceneController {
    /// Fixed crossfade duration between one scene and the next -- not
    /// user-facing, per the design spec's "fixed constants over sliders"
    /// preference.
    private static let sceneCrossfadeDuration: TimeInterval = 1.5

    private let pool: ImagePool
    private var settings: VintagePrintsSettings
    private var sceneViews: [VintagePrintsSceneView] = []
    private var timer: Timer?
    private var isPaused = false

    init(pool: ImagePool, settings: VintagePrintsSettings) {
        self.pool = pool
        self.settings = settings
    }

    func start(sceneViews: [VintagePrintsSceneView]) {
        self.sceneViews = sceneViews
        showNextScene()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        sceneViews = []
    }

    func updateSettings(_ settings: VintagePrintsSettings) {
        self.settings = settings
    }

    /// Freezes/resumes every screen's focal-print animation and the scene
    /// timer itself, mirroring `DesktopWindowController.setPaused(_:)`'s
    /// existing masonry-mode pause behavior.
    func setPaused(_ paused: Bool) {
        isPaused = paused
        if paused {
            timer?.invalidate()
            timer = nil
        } else if !sceneViews.isEmpty {
            scheduleTimer()
        }
        sceneViews.forEach { $0.setPaused(paused) }
    }

    private func scheduleTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: settings.sceneDurationSeconds, repeats: false) { [weak self] _ in
            self?.showNextScene()
        }
    }

    private func showNextScene() {
        let assetURLs = pool.assets.map(\.url)
        let scene = VintagePrintsSceneComposer.makeScene(assetPool: assetURLs)
        guard !scene.prints.isEmpty else {
            // Not enough photos in the pool yet (e.g. collection still
            // loading); try again next cycle rather than showing nothing
            // forever.
            if !isPaused { scheduleTimer() }
            return
        }

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let decoded: [CGImage?] = scene.assetURLs.map { url in
                NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                let images = decoded.compactMap { $0 }
                guard images.count == decoded.count else {
                    // A file failed to decode (e.g. deleted mid-scan); skip
                    // this scene rather than showing a partially-broken
                    // pile, and try again next cycle.
                    if !self.isPaused { self.scheduleTimer() }
                    return
                }
                for sceneView in self.sceneViews {
                    sceneView.showScene(
                        scene,
                        images: images,
                        transitionDuration: Self.sceneCrossfadeDuration,
                        focalAnimationDuration: self.settings.sceneDurationSeconds
                    )
                }
                if !self.isPaused { self.scheduleTimer() }
            }
        }
    }
}
