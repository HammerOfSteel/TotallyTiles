// Tests/WallpaperEngineKitTests/Power/PowerVisibilityObserverTests.swift
import XCTest
@testable import WallpaperEngineKit

final class FakePowerStateProvider: PowerStateProvider {
    var isOnBatteryPower: Bool = false
    private var onChange: ((Bool) -> Void)?

    func startObserving(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
    }

    func stopObserving() {
        onChange = nil
    }

    func simulateBatteryChange(_ onBattery: Bool) {
        isOnBatteryPower = onBattery
        onChange?(onBattery)
    }
}

final class PowerVisibilityObserverTests: XCTestCase {
    func testPausesWhenBatteryToggleEnabledAndOnBattery() {
        let provider = FakePowerStateProvider()
        let observer = PowerVisibilityObserver(powerStateProvider: provider, pauseOnBattery: true, pauseWhenNotVisible: true)
        observer.start()
        XCTAssertFalse(observer.shouldPauseRendering)

        provider.simulateBatteryChange(true)
        XCTAssertTrue(observer.shouldPauseRendering)
    }

    func testDoesNotPauseForBatteryWhenToggleDisabled() {
        let provider = FakePowerStateProvider()
        let observer = PowerVisibilityObserver(powerStateProvider: provider, pauseOnBattery: false, pauseWhenNotVisible: true)
        observer.start()
        provider.simulateBatteryChange(true)
        XCTAssertFalse(observer.shouldPauseRendering)
    }

    func testPausesWhenDesktopNotVisible() {
        let provider = FakePowerStateProvider()
        let observer = PowerVisibilityObserver(powerStateProvider: provider, pauseOnBattery: true, pauseWhenNotVisible: true)
        observer.start()
        observer.setDesktopVisible(false)
        XCTAssertTrue(observer.shouldPauseRendering)
        observer.setDesktopVisible(true)
        XCTAssertFalse(observer.shouldPauseRendering)
    }

    func testOnShouldPauseChangedFiresOnTransition() {
        let provider = FakePowerStateProvider()
        let observer = PowerVisibilityObserver(powerStateProvider: provider, pauseOnBattery: true, pauseWhenNotVisible: true)
        var receivedValues: [Bool] = []
        observer.onShouldPauseChanged = { receivedValues.append($0) }
        observer.start()
        provider.simulateBatteryChange(true)
        provider.simulateBatteryChange(false)
        XCTAssertEqual(receivedValues, [true, false])
    }
}
