import Foundation

/// One node in a scanned directory tree. `size` is allocated (on-disk) bytes,
/// matching Finder's "size on disk" — the number that actually frees up when
/// the item is deleted.
public final class DiskItem: Identifiable {
    public let url: URL
    public let name: String
    public let isDirectory: Bool
    public internal(set) var size: UInt64
    /// Files (not directories) in this subtree; 1 for a file node.
    public internal(set) var fileCount: Int
    /// Children at or above the scanner's pruning threshold, largest first.
    /// Smaller descendants still count toward `size` but are not materialized.
    public internal(set) var children: [DiskItem]

    public var id: URL { url }

    init(url: URL, isDirectory: Bool, size: UInt64 = 0, fileCount: Int = 0, children: [DiskItem] = []) {
        self.url = url
        self.name = url.lastPathComponent
        self.isDirectory = isDirectory
        self.size = size
        self.fileCount = fileCount
        self.children = children
    }

    private func isAncestor(of other: URL) -> Bool {
        let a = url.pathComponents
        let b = other.pathComponents
        return b.count > a.count && Array(b.prefix(a.count)) == a
    }

    /// Call after `url` (of `removed` bytes) was moved to the Trash: subtracts
    /// the size along the materialized path and detaches the node itself if it
    /// was materialized. Works even for URLs pruned below the child threshold.
    public func didRemove(url removedURL: URL, size removed: UInt64, fileCount removedFiles: Int) {
        guard self.url == removedURL || isAncestor(of: removedURL) else { return }
        var node = self
        while true {
            node.size = node.size >= removed ? node.size - removed : 0
            node.fileCount = max(0, node.fileCount - removedFiles)
            if let index = node.children.firstIndex(where: { $0.url == removedURL }) {
                node.children.remove(at: index)
                return
            }
            guard let next = node.children.first(where: { $0.isAncestor(of: removedURL) }) else { return }
            node = next
        }
    }
}

/// A large file surfaced during a scan, independent of where it sits in the tree.
public struct LargeFile: Identifiable, Equatable {
    public let url: URL
    public let size: UInt64
    public var id: URL { url }
}

public struct DiskScanProgress {
    public let filesScanned: Int
    public let bytesScanned: UInt64
    public let currentDirectory: String
}

/// Recursively sizes a directory tree, CleanMyMac-Space-Lens style. One scanner
/// per scan; `cancel()` is safe to call from another thread.
public final class DiskScanner {
    public struct Options {
        /// Children smaller than this are folded into their parent's size
        /// without materializing a node (bounds memory on huge trees).
        public var minChildSize: UInt64 = 1 << 20          // 1 MB
        public var largeFileMinSize: UInt64 = 50 << 20     // 50 MB
        public var largeFileLimit = 100
        public init() {}
    }

    public let options: Options
    /// Files ≥ `largeFileMinSize` seen during the scan, largest first.
    public private(set) var largestFiles: [LargeFile] = []
    /// Directories that couldn't be read (permissions / TCC).
    public private(set) var skippedDirectories = 0

    private let lock = NSLock()
    private var _cancelled = false
    private var filesScanned = 0
    private var bytesScanned: UInt64 = 0
    private var progress: ((DiskScanProgress) -> Void)?

    public init(options: Options = Options()) {
        self.options = options
    }

    public func cancel() {
        lock.lock(); _cancelled = true; lock.unlock()
    }

    private var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return _cancelled
    }

    /// Scan `root` synchronously (call off the main thread). `progress` is
    /// invoked on the scanning thread, throttled by file count.
    /// Throws `CancellationError` if `cancel()` was called.
    public func scan(_ root: URL, progress: ((DiskScanProgress) -> Void)? = nil) throws -> DiskItem {
        self.progress = progress
        largestFiles = []
        skippedDirectories = 0
        filesScanned = 0
        bytesScanned = 0
        let item = try scanDirectory(root)
        largestFiles.sort { $0.size > $1.size }
        if largestFiles.count > options.largeFileLimit {
            largestFiles.removeLast(largestFiles.count - options.largeFileLimit)
        }
        return item
    }

    private static let resourceKeys: [URLResourceKey] = [
        .isDirectoryKey, .isSymbolicLinkKey, .isVolumeKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey,
    ]

    private func scanDirectory(_ url: URL) throws -> DiskItem {
        if isCancelled { throw CancellationError() }
        let node = DiskItem(url: url, isDirectory: true)
        let contents: [URL]
        do {
            contents = try FileManager.default.contentsOfDirectory(
                at: url, includingPropertiesForKeys: Self.resourceKeys, options: [])
        } catch {
            skippedDirectories += 1
            return node
        }

        for child in contents {
            guard let values = try? child.resourceValues(forKeys: Set(Self.resourceKeys)) else { continue }
            // Don't follow symlinks (avoids cycles and double counting); the
            // link itself is a few bytes, counted as a file.
            let isSymlink = values.isSymbolicLink ?? false
            if !isSymlink, values.isVolume ?? false {
                continue   // foreign mount point (e.g. /Volumes/*, /System/Volumes/*)
            }
            let isDirectory = !isSymlink && (values.isDirectory ?? false)
            // Rebuild the child URL from the parent: contentsOfDirectory returns
            // symlink-resolved URLs (/var → /private/var), which would make tree
            // URLs incomparable with the scan root's form.
            let childURL = url.appendingPathComponent(child.lastPathComponent, isDirectory: isDirectory)
            if isDirectory {
                let sub = try scanDirectory(childURL)
                node.size &+= sub.size
                node.fileCount += sub.fileCount
                if sub.size >= options.minChildSize {
                    node.children.append(sub)
                }
            } else {
                let size = UInt64(values.totalFileAllocatedSize
                    ?? values.fileAllocatedSize
                    ?? values.fileSize
                    ?? 0)
                node.size &+= size
                node.fileCount += 1
                if size >= options.minChildSize {
                    node.children.append(DiskItem(url: childURL, isDirectory: false, size: size, fileCount: 1))
                }
                if size >= options.largeFileMinSize {
                    collectLargeFile(LargeFile(url: childURL, size: size))
                }
                tickFile(size, in: url)
                if isCancelled { throw CancellationError() }
            }
        }
        node.children.sort { $0.size > $1.size }
        return node
    }

    private func tickFile(_ size: UInt64, in directory: URL) {
        filesScanned += 1
        bytesScanned &+= size
        if filesScanned & 0x3FF == 0 {   // every 1024 files
            progress?(DiskScanProgress(
                filesScanned: filesScanned,
                bytesScanned: bytesScanned,
                currentDirectory: directory.path))
        }
    }

    private func collectLargeFile(_ file: LargeFile) {
        largestFiles.append(file)
        // Keep the buffer bounded; final sort/trim happens at the end of scan().
        if largestFiles.count > options.largeFileLimit * 4 {
            largestFiles.sort { $0.size > $1.size }
            largestFiles.removeLast(largestFiles.count - options.largeFileLimit)
        }
    }
}

/// Capacity of the volume containing a URL, matching Finder / About This Mac
/// ("important usage" counts purgeable space as available).
public struct VolumeInfo {
    public let total: UInt64
    public let available: UInt64
    public var used: UInt64 { total > available ? total - available : 0 }
    public var usedFraction: Double { total == 0 ? 0 : Double(used) / Double(total) }

    public static func containing(_ url: URL) -> VolumeInfo? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? url.resourceValues(forKeys: keys),
              let total = values.volumeTotalCapacity,
              let available = values.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return VolumeInfo(total: UInt64(total), available: UInt64(clamping: available))
    }
}
