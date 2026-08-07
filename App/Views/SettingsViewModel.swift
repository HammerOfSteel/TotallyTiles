// App/Views/SettingsViewModel.swift
import Foundation
import AppKit
import WallpaperEngineKit

final class SettingsViewModel: ObservableObject {
    private let settingsStore: SettingsStore
    @Published var settings: PersistedSettings

    init(settingsStore: SettingsStore) {
        self.settingsStore = settingsStore
        self.settings = settingsStore.settings
    }

    private func mutate(_ block: (inout PersistedSettings) -> Void) {
        settingsStore.update(block)
        try? settingsStore.save()
        settings = settingsStore.settings
    }

    func addCollection(url: URL) {
        guard let bookmarkData = try? CollectionBookmark.makeBookmarkData(for: url) else { return }
        let collection = Collection(name: url.lastPathComponent, bookmarkData: bookmarkData)
        mutate {
            $0.collections.append(collection)
            if $0.activeCollectionID == nil {
                $0.activeCollectionID = collection.id
            }
        }
    }

    func removeCollection(id: UUID) {
        mutate {
            $0.collections.removeAll { $0.id == id }
            if $0.activeCollectionID == id {
                $0.activeCollectionID = $0.collections.first?.id
            }
        }
    }

    func setActiveCollection(id: UUID) {
        mutate { $0.activeCollectionID = id }
    }

    func setActiveLayoutPreset(id: String) {
        mutate { $0.activeLayoutPresetID = id }
    }

    func setAutoMasonryEnabled(_ enabled: Bool) {
        mutate { $0.autoMasonryEnabled = enabled }
    }

    func setAutoMasonryColumnCount(_ count: Int) {
        mutate { $0.autoMasonryColumnCount = count }
    }

    func setTransitionStyle(_ style: TransitionStyle) {
        mutate { $0.transitionStyle = style }
    }

    func setWallpaperMode(_ mode: WallpaperMode) {
        mutate { $0.wallpaperMode = mode }
    }

    func setVintagePrintsSettings(_ settings: VintagePrintsSettings) {
        mutate { $0.vintagePrints = settings }
    }

    func setTiming(_ timing: TimingSettings) {
        mutate { $0.timing = timing }
    }

    func setPauseOnBattery(_ value: Bool) {
        mutate { $0.pauseOnBattery = value }
    }

    func setPauseWhenNotVisible(_ value: Bool) {
        mutate { $0.pauseWhenNotVisible = value }
    }

    func setLaunchAtLogin(_ value: Bool) {
        mutate { $0.launchAtLogin = value }
    }
}
