// Sources/WallpaperEngineKit/Power/PowerVisibilityObserver.swift
import Foundation

/// Abstraction over the real power-source state so this type is unit
/// testable without touching IOKit/NSWorkspace directly. The app target
/// provides a concrete `NSWorkspacePowerStateProvider` (built in Task 15)
/// that bridges IOKit power-source notifications to this protocol.
public protocol PowerStateProvider {
    var isOnBatteryPower: Bool { get }
    func startObserving(onChange: @escaping (Bool) -> Void)
    func stopObserving()
}

/// Combines battery-power state and desktop-visibility state into a single
/// `shouldPauseRendering` signal, each independently togglable per the
/// spec's Settings -> General power-saving toggles.
public final class PowerVisibilityObserver {
    private let powerStateProvider: PowerStateProvider
    private var pauseOnBattery: Bool
    private var pauseWhenNotVisible: Bool
    private var isOnBattery = false
    private var isDesktopVisible = true

    public private(set) var shouldPauseRendering = false
    public var onShouldPauseChanged: ((Bool) -> Void)?

    public init(powerStateProvider: PowerStateProvider, pauseOnBattery: Bool, pauseWhenNotVisible: Bool) {
        self.powerStateProvider = powerStateProvider
        self.pauseOnBattery = pauseOnBattery
        self.pauseWhenNotVisible = pauseWhenNotVisible
    }

    public func start() {
        isOnBattery = powerStateProvider.isOnBatteryPower
        powerStateProvider.startObserving { [weak self] onBattery in
            self?.isOnBattery = onBattery
            self?.recompute()
        }
        recompute()
    }

    public func stop() {
        powerStateProvider.stopObserving()
    }

    public func setDesktopVisible(_ visible: Bool) {
        isDesktopVisible = visible
        recompute()
    }

    public func updateSettings(pauseOnBattery: Bool, pauseWhenNotVisible: Bool) {
        self.pauseOnBattery = pauseOnBattery
        self.pauseWhenNotVisible = pauseWhenNotVisible
        recompute()
    }

    private func recompute() {
        let newValue = (pauseOnBattery && isOnBattery) || (pauseWhenNotVisible && !isDesktopVisible)
        guard newValue != shouldPauseRendering else { return }
        shouldPauseRendering = newValue
        onShouldPauseChanged?(newValue)
    }
}
