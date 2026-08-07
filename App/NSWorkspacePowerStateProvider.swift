// App/NSWorkspacePowerStateProvider.swift
import Foundation
import IOKit.ps
import WallpaperEngineKit

/// Bridges macOS's IOKit power-source API to WallpaperEngineKit's
/// PowerStateProvider protocol so PowerVisibilityObserver can react to
/// battery/AC transitions without depending on IOKit itself.
final class NSWorkspacePowerStateProvider: PowerStateProvider {
    private var runLoopSource: CFRunLoopSource?
    private var onChange: ((Bool) -> Void)?

    var isOnBatteryPower: Bool {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else { return false }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any],
                  let state = description[kIOPSPowerSourceStateKey] as? String
            else { continue }
            return state == kIOPSBatteryPowerValue
        }
        return false
    }

    func startObserving(onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        let context = Unmanaged.passUnretained(self).toOpaque()
        let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let provider = Unmanaged<NSWorkspacePowerStateProvider>.fromOpaque(context).takeUnretainedValue()
            provider.onChange?(provider.isOnBatteryPower)
        }, context).takeRetainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        runLoopSource = source
    }

    func stopObserving() {
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .defaultMode)
        }
        runLoopSource = nil
        onChange = nil
    }
}
