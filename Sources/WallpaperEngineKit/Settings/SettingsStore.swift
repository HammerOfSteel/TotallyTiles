// Sources/WallpaperEngineKit/Settings/SettingsStore.swift
import Foundation

/// The full set of user-configurable state, persisted as JSON in
/// Application Support. Small scalar prefs could alternatively live in
/// UserDefaults per the spec, but keeping everything in one JSON document
/// keeps SettingsStore's read/write path simple and atomic; UserDefaults
/// mirroring (if ever needed for defaults-domain introspection) can be
/// layered on top without changing this type.
public struct PersistedSettings: Codable, Equatable {
    public var collections: [Collection]
    public var activeCollectionID: UUID?
    public var activeLayoutPresetID: String
    public var autoMasonryEnabled: Bool
    public var autoMasonryColumnCount: Int
    public var transitionStyle: TransitionStyle
    public var timing: TimingSettings
    public var wallpaperMode: WallpaperMode
    public var vintagePrints: VintagePrintsSettings
    public var pauseOnBattery: Bool
    public var pauseWhenNotVisible: Bool
    public var launchAtLogin: Bool

    public static let `default` = PersistedSettings(
        collections: [],
        activeCollectionID: nil,
        activeLayoutPresetID: "classic-masonry",
        autoMasonryEnabled: false,
        autoMasonryColumnCount: 4,
        transitionStyle: .crossfade,
        timing: .default,
        wallpaperMode: .masonryGrid,
        vintagePrints: .default,
        pauseOnBattery: true,
        pauseWhenNotVisible: true,
        launchAtLogin: false
    )
}

/// Loads and persists PersistedSettings as JSON at a given file URL (the app
/// target points this at Application Support/TotallyTiles/settings.json).
public final class SettingsStore {
    private let fileURL: URL
    public private(set) var settings: PersistedSettings

    public init(fileURL: URL) {
        self.fileURL = fileURL
        self.settings = (try? Self.load(from: fileURL)) ?? .default
    }

    public func update(_ mutate: (inout PersistedSettings) -> Void) {
        mutate(&settings)
    }

    public func save() throws {
        let data = try JSONEncoder().encode(settings)
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: fileURL, options: .atomic)
    }

    public func reload() throws {
        settings = try Self.load(from: fileURL)
    }

    private static func load(from fileURL: URL) throws -> PersistedSettings {
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode(PersistedSettings.self, from: data)
    }
}
