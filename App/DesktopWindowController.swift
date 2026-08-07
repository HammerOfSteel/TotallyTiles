// App/DesktopWindowController.swift
import AppKit
import WallpaperEngineKit

final class DesktopWindowController: TileSchedulerDelegate {
    private let settingsStore: SettingsStore
    private var windows: [NSWindow] = []
    private var tileViewsByWindow: [[String: TileView]] = []
    private let pool = ImagePool()
    private var scheduler: TileScheduler?
    private var folderWatcher: FolderWatcher?
    private var loadedCollectionID: UUID?
    private var screenParametersObserver: NSObjectProtocol?
    private lazy var vintagePrintsController = VintagePrintsSceneController(
        pool: pool,
        settings: settingsStore.settings.vintagePrints
    )
    private lazy var powerVisibilityObserver = PowerVisibilityObserver(
        powerStateProvider: NSWorkspacePowerStateProvider(),
        pauseOnBattery: settingsStore.settings.pauseOnBattery,
        pauseWhenNotVisible: settingsStore.settings.pauseWhenNotVisible
    )

    init(settingsStore: SettingsStore) {
        self.settingsStore = settingsStore
    }

    func start() {
        loadActiveCollectionIntoPool()
        rebuildWindows()
        powerVisibilityObserver.onShouldPauseChanged = { [weak self] shouldPause in
            self?.setPaused(shouldPause)
        }
        powerVisibilityObserver.start()
        startScheduler()

        // Display reconfiguration (external monitor connect/disconnect,
        // lid close switching the active display, resolution change) must
        // rebuild the per-screen windows/tiles for the new NSScreen.screens
        // set, otherwise stale window frames/geometry persist on the wrong
        // screen size.
        screenParametersObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.rebuildWindows()
            self?.startScheduler()
        }
    }

    func stop() {
        scheduler?.stop()
        folderWatcher?.stop()
        powerVisibilityObserver.stop()
        if let screenParametersObserver {
            NotificationCenter.default.removeObserver(screenParametersObserver)
            self.screenParametersObserver = nil
        }
        windows.forEach { $0.orderOut(nil) }
    }

    func setPaused(_ paused: Bool) {
        switch settingsStore.settings.wallpaperMode {
        case .masonryGrid:
            if paused {
                scheduler?.stop()
            } else {
                startScheduler()
            }
            for tileViews in tileViewsByWindow {
                for tileView in tileViews.values {
                    tileView.setIdleAnimationPaused(paused)
                }
            }
        case .vintagePrints:
            vintagePrintsController.setPaused(paused)
        }
    }

    /// Tears down existing desktop windows and creates one borderless,
    /// click-through window per connected screen. In Masonry Grid mode each
    /// window hosts an identical mirrored set of TileViews positioned via
    /// the active layout preset; in Vintage Prints mode each window instead
    /// hosts one full-screen VintagePrintsSceneView, all driven by a single
    /// shared VintagePrintsSceneController so every screen mirrors the same
    /// scene.
    func rebuildWindows() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        tileViewsByWindow.removeAll()
        vintagePrintsController.stop()

        func makeWindow(for screen: NSScreen) -> NSWindow {
            let window = NSWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            // AppKit's NSWindow(contentRect:screen:) initializer miscalculates
            // the window's origin when the passed-in `screen` is a non-main
            // display whose backingScaleFactor differs from the main screen's
            // (e.g. a 1x external monitor alongside a 2x built-in Retina
            // display): the resulting window.frame.origin comes out scaled
            // incorrectly (observed doubled) even though contentRect was
            // already correct in that screen's own global points. Explicitly
            // re-asserting the frame after init works around this and is the
            // standard fix for this well-known AppKit quirk.
            window.setFrame(screen.frame, display: false)
            window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
            window.ignoresMouseEvents = true
            window.collectionBehavior = [.canJoinAllSpaces, .stationary]
            window.backgroundColor = .black
            window.isOpaque = true
            return window
        }

        switch settingsStore.settings.wallpaperMode {
        case .masonryGrid:
            let preset = LayoutPresets.all.first { $0.id == settingsStore.settings.activeLayoutPresetID }
                ?? LayoutPresets.classicMasonry

            for screen in NSScreen.screens {
                let window = makeWindow(for: screen)
                let rects = GridGeometry.resolve(preset: preset, screenSize: screen.frame.size)
                let contentView = NSView(frame: screen.frame)
                var tileViews: [String: TileView] = [:]
                for (index, rect) in rects.enumerated() {
                    let tileID = "tile-\(index)"
                    let tileView = TileView(frame: rect)
                    contentView.addSubview(tileView)
                    tileViews[tileID] = tileView
                }
                window.contentView = contentView
                window.orderFrontRegardless()

                windows.append(window)
                tileViewsByWindow.append(tileViews)
            }

        case .vintagePrints:
            var sceneViews: [VintagePrintsSceneView] = []
            for screen in NSScreen.screens {
                let window = makeWindow(for: screen)
                let sceneView = VintagePrintsSceneView(frame: NSRect(origin: .zero, size: screen.frame.size))
                window.contentView = sceneView
                window.orderFrontRegardless()

                windows.append(window)
                sceneViews.append(sceneView)
            }
            vintagePrintsController.updateSettings(settingsStore.settings.vintagePrints)
            vintagePrintsController.start(sceneViews: sceneViews)
        }
    }

    private func loadActiveCollectionIntoPool() {
        folderWatcher?.stop()
        folderWatcher = nil

        guard let activeID = settingsStore.settings.activeCollectionID,
              let collection = settingsStore.settings.collections.first(where: { $0.id == activeID }),
              let resolved = CollectionBookmark.resolve(collection.bookmarkData)
        else {
            loadedCollectionID = nil
            return
        }
        loadedCollectionID = activeID

        // Reset the pool's contents to exactly the newly-scanned folder so a
        // collection switch doesn't leave stale assets from the prior one.
        for stale in pool.assets {
            pool.remove(url: stale.url)
        }
        for asset in FolderScanner.scan(rootURL: resolved.url) {
            pool.add(asset)
        }

        let watcher = FolderWatcher(rootURL: resolved.url) { [weak self] freshAssets in
            // FolderWatcher's DispatchSource callback fires on a background
            // queue; ImagePool documents single-writer/main-queue access, so
            // hop to main before mutating it.
            DispatchQueue.main.async {
                guard let self else { return }
                let freshURLs = Set(freshAssets.map(\.url))
                for existing in self.pool.assets where !freshURLs.contains(existing.url) {
                    self.pool.remove(url: existing.url)
                }
                for asset in freshAssets {
                    self.pool.add(asset)
                }
            }
        }
        watcher.start()
        folderWatcher = watcher
    }

    private func startScheduler() {
        scheduler?.stop()
        let tileIDs = tileViewsByWindow.first.map { Array($0.keys) } ?? []
        guard !tileIDs.isEmpty else { return }
        let scheduler = TileScheduler(
            tileIDs: tileIDs,
            pool: pool,
            timing: settingsStore.settings.timing,
            delegate: self
        )
        self.scheduler = scheduler
        scheduler.start()
    }

    // MARK: - TileSchedulerDelegate

    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldPreload asset: ImageAsset, completion: @escaping (Bool) -> Void) {
        let group = DispatchGroup()
        var anySucceeded = false
        for tileViews in tileViewsByWindow {
            guard let tileView = tileViews[tileID] else { continue }
            group.enter()
            tileView.preload(url: asset.url) { succeeded in
                anySucceeded = anySucceeded || succeeded
                group.leave()
            }
        }
        group.notify(queue: .main) { completion(anySucceeded) }
    }

    /// Renders the first desktop window's content view into an NSImage for
    /// the SwiftUI live preview to mirror, avoiding a second live rendering
    /// pipeline duplicated from the real desktop windows.
    func snapshotImage() -> NSImage? {
        guard let contentView = windows.first?.contentView else { return nil }
        guard let bitmapRep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) else { return nil }
        contentView.cacheDisplay(in: contentView.bounds, to: bitmapRep)
        let image = NSImage(size: contentView.bounds.size)
        image.addRepresentation(bitmapRep)
        return image
    }

    /// Called by MainWindowView whenever settings change so layout/transition/
    /// timing/collection/power-saving/wallpaper-mode edits apply immediately
    /// rather than only on next launch.
    func settingsDidChange() {
        if settingsStore.settings.activeCollectionID != loadedCollectionID {
            loadActiveCollectionIntoPool()
        }

        switch settingsStore.settings.wallpaperMode {
        case .masonryGrid:
            let activeTileIDs = tileViewsByWindow.first.map { Array($0.keys) } ?? []
            let currentPresetStillApplies = !tileViewsByWindow.isEmpty && activeTileIDs.count == GridGeometry.resolve(
                preset: LayoutPresets.all.first { $0.id == settingsStore.settings.activeLayoutPresetID } ?? LayoutPresets.classicMasonry,
                screenSize: windows.first?.frame.size ?? .zero
            ).count
            if !currentPresetStillApplies {
                rebuildWindows()
                startScheduler()
            }
            scheduler?.updateTiming(settingsStore.settings.timing)
        case .vintagePrints:
            if tileViewsByWindow.isEmpty == false || windows.isEmpty {
                // Was in Masonry Grid mode (or has no windows yet); rebuild
                // into the Vintage Prints scene windows.
                rebuildWindows()
            }
            vintagePrintsController.updateSettings(settingsStore.settings.vintagePrints)
        }

        powerVisibilityObserver.updateSettings(
            pauseOnBattery: settingsStore.settings.pauseOnBattery,
            pauseWhenNotVisible: settingsStore.settings.pauseWhenNotVisible
        )
    }

    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldSwapTo asset: ImageAsset) {
        let style = settingsStore.settings.transitionStyle
        let duration = settingsStore.settings.timing.effectiveFadeDuration()
        let estimatedIdleDuration = settingsStore.settings.timing.effectiveMaxSwapInterval()
        for tileViews in tileViewsByWindow {
            tileViews[tileID]?.swap(to: asset.url, style: style, duration: duration, estimatedIdleDuration: estimatedIdleDuration)
        }
    }
}
