// Sources/WallpaperEngineKit/Content/Collection.swift
import Foundation

/// A user-added folder, persisted as a security-scoped bookmark so access
/// survives relaunch (required for folders outside the app sandbox, e.g.
/// via NSOpenPanel). `isValid` is set to false when the bookmark can no
/// longer be resolved (folder moved/deleted, permission revoked).
public struct Collection: Identifiable, Codable, Equatable {
    public let id: UUID
    public var name: String
    public var bookmarkData: Data
    public var isValid: Bool

    public init(id: UUID = UUID(), name: String, bookmarkData: Data, isValid: Bool = true) {
        self.id = id
        self.name = name
        self.bookmarkData = bookmarkData
        self.isValid = isValid
    }
}

/// Wraps macOS security-scoped bookmark creation/resolution so the rest of
/// the engine never touches `NSURL` bookmark APIs directly.
public enum CollectionBookmark {
    public static func makeBookmarkData(for url: URL) throws -> Data {
        try url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    /// Resolves bookmark data back to a URL. Returns nil if the bookmark is
    /// corrupt or cannot be resolved at all (distinct from `isStale`, which
    /// means resolvable but should be refreshed).
    public static func resolve(_ bookmarkData: Data) -> (url: URL, isStale: Bool)? {
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else { return nil }
        return (url, isStale)
    }
}
