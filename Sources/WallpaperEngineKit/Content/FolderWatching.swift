import Foundation

/// Watches a collection's root folder for filesystem changes using
/// DispatchSource (works uniformly across sandboxed and non-sandboxed
/// builds, unlike raw FSEventStream). On any change it re-scans the folder
/// and reports the fresh asset list, rather than diffing individual events —
/// simple, correct, and fast enough for typical photo-folder sizes.
public final class FolderWatcher {
    private let rootURL: URL
    private let onChange: ([ImageAsset]) -> Void
    private var source: DispatchSourceFileSystemObject?
    private var fileDescriptor: CInt = -1
    public private(set) var isWatching = false

    public init(rootURL: URL, onChange: @escaping ([ImageAsset]) -> Void) {
        self.rootURL = rootURL
        self.onChange = onChange
    }

    public func start() {
        guard !isWatching else { return }
        fileDescriptor = open(rootURL.path, O_EVTONLY)
        guard fileDescriptor >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: [.write, .delete, .rename, .extend],
            queue: DispatchQueue.global(qos: .utility)
        )
        source.setEventHandler { [weak self] in
            guard let self else { return }
            let assets = FolderScanner.scan(rootURL: self.rootURL)
            self.onChange(assets)
        }
        source.setCancelHandler { [weak self] in
            guard let self, self.fileDescriptor >= 0 else { return }
            close(self.fileDescriptor)
            self.fileDescriptor = -1
        }
        source.resume()
        self.source = source
        isWatching = true
    }

    public func stop() {
        guard isWatching else { return }
        source?.cancel()
        source = nil
        isWatching = false
    }
}
