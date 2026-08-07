// Tests/WallpaperEngineKitTests/Transitions/TimingSettingsTests.swift
import XCTest
@testable import WallpaperEngineKit

final class TimingSettingsTests: XCTestCase {
    func testDefaultMatchesReferenceImplementationJitterBounds() {
        let defaults = TimingSettings.default
        XCTAssertEqual(defaults.swapIntervalMinSeconds, 7.0, accuracy: 0.01)
        XCTAssertEqual(defaults.swapIntervalMaxSeconds, 14.0, accuracy: 0.01)
        XCTAssertEqual(defaults.fadeDurationSeconds, 1.4, accuracy: 0.01)
        XCTAssertEqual(defaults.initialStaggerSeconds, 1.3, accuracy: 0.01)
        XCTAssertEqual(defaults.animationSpeedMultiplier, 1.0, accuracy: 0.01)
    }

    func testEffectiveFadeDurationScalesWithSpeedMultiplier() {
        var settings = TimingSettings.default
        settings.animationSpeedMultiplier = 2.0
        XCTAssertEqual(settings.effectiveFadeDuration(), settings.fadeDurationSeconds / 2.0, accuracy: 0.001)
    }

    func testRandomizedSwapIntervalStaysWithinBounds() {
        let settings = TimingSettings.default
        for _ in 0..<200 {
            let interval = settings.randomizedSwapInterval()
            XCTAssertGreaterThanOrEqual(interval, settings.swapIntervalMinSeconds / settings.animationSpeedMultiplier)
            XCTAssertLessThanOrEqual(interval, settings.swapIntervalMaxSeconds / settings.animationSpeedMultiplier)
        }
    }

    func testTransitionStyleHasFiveCases() {
        XCTAssertEqual(TransitionStyle.allCases.count, 5)
        XCTAssertEqual(TransitionStyle.crossfade.rawValue, "crossfade")
        XCTAssertEqual(TransitionStyle.vintagePrints.rawValue, "vintagePrints")
    }
}
