// Sources/WallpaperEngineKit/Scheduling/TileScheduler.swift
import Foundation

/// Abstraction over a cancellable timer so tests can inject a synchronous
/// fake instead of waiting on real wall-clock `Timer`/`DispatchSourceTimer`
/// instances.
public protocol SchedulerTimer {
    func invalidate()
}

extension Timer: SchedulerTimer {}

/// Receives preload and swap requests for a specific tile. The app target's
/// TileView (Task 17) implements this to drive its front/back CALayers.
public protocol TileSchedulerDelegate: AnyObject {
    func tileScheduler(
        _ scheduler: TileScheduler,
        tileID: String,
        shouldPreload asset: ImageAsset,
        completion: @escaping (Bool) -> Void
    )
    func tileScheduler(_ scheduler: TileScheduler, tileID: String, shouldSwapTo asset: ImageAsset)
}

/// Owns one independent, jittered timer per tile. On each fire it asks the
/// pool for a new candidate asset (excluding whatever the tile is currently
/// showing is the delegate's responsibility to track), asks the delegate to
/// preload it, and only calls shouldSwapTo if the preload succeeds -- so a
/// deleted/broken source file never causes a visible glitch. Mirrors the
/// reference implementation's preload -> crossfade -> promote pattern.
public final class TileScheduler {
    public static func defaultTimerFactory(interval: TimeInterval, callback: @escaping () -> Void) -> SchedulerTimer {
        Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { _ in callback() }
    }

    private let tileIDs: [String]
    private let pool: ImagePool
    private var timing: TimingSettings
    private weak var delegate: TileSchedulerDelegate?
    private let timerFactory: (TimeInterval, @escaping () -> Void) -> SchedulerTimer
    private var activeTimers: [String: SchedulerTimer] = [:]
    private var currentURLs: [String: URL] = [:]

    public init(
        tileIDs: [String],
        pool: ImagePool,
        timing: TimingSettings,
        delegate: TileSchedulerDelegate,
        timerFactory: @escaping (TimeInterval, @escaping () -> Void) -> SchedulerTimer = TileScheduler.defaultTimerFactory
    ) {
        self.tileIDs = tileIDs
        self.pool = pool
        self.timing = timing
        self.delegate = delegate
        self.timerFactory = timerFactory
    }

    public func start() {
        for tileID in tileIDs {
            scheduleNextCycle(for: tileID, initial: true)
        }
    }

    public func stop() {
        activeTimers.values.forEach { $0.invalidate() }
        activeTimers.removeAll()
    }

    public func updateTiming(_ timing: TimingSettings) {
        self.timing = timing
    }

    private func scheduleNextCycle(for tileID: String, initial: Bool) {
        let interval = initial ? timing.initialStaggerSeconds : timing.randomizedSwapInterval()
        let timer = timerFactory(interval) { [weak self] in
            self?.fireCycle(for: tileID)
        }
        activeTimers[tileID] = timer
    }

    private func fireCycle(for tileID: String) {
        guard let asset = pool.randomAsset(excluding: currentURLs[tileID]) else {
            scheduleNextCycle(for: tileID, initial: false)
            return
        }
        delegate?.tileScheduler(self, tileID: tileID, shouldPreload: asset) { [weak self] succeeded in
            guard let self else { return }
            if succeeded {
                self.currentURLs[tileID] = asset.url
                self.delegate?.tileScheduler(self, tileID: tileID, shouldSwapTo: asset)
            }
            self.scheduleNextCycle(for: tileID, initial: false)
        }
    }
}
