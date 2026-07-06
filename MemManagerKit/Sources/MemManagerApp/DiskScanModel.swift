import Foundation
import Combine
import MemManagerKit

/// Drives the Space panel: runs a DiskScanner off the main thread, publishes
/// progress and the finished tree, and handles Move to Trash (recoverable —
/// this app never deletes permanently).
@MainActor
final class DiskScanModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case scanning
        case done
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var root: DiskItem?
    @Published private(set) var scannedURL: URL?
    @Published private(set) var largestFiles: [LargeFile] = []
    @Published private(set) var progress: DiskScanProgress?
    @Published private(set) var skippedDirectories = 0
    @Published private(set) var volume: VolumeInfo?
    @Published var trashError: String?

    private var scanner: DiskScanner?
    private var scanTask: Task<Void, Never>?

    init() {
        volume = VolumeInfo.containing(FileManager.default.homeDirectoryForCurrentUser)
    }

    func scan(_ url: URL) {
        cancel()
        phase = .scanning
        root = nil
        scannedURL = url
        largestFiles = []
        progress = nil
        skippedDirectories = 0
        volume = VolumeInfo.containing(url) ?? volume

        let scanner = DiskScanner()
        self.scanner = scanner
        scanTask = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                var lastUpdate = Date.distantPast
                let root = try scanner.scan(url) { prog in
                    // Throttle main-actor hops; the scanner already throttles by file count.
                    let now = Date()
                    guard now.timeIntervalSince(lastUpdate) > 0.15 else { return }
                    lastUpdate = now
                    Task { @MainActor [weak self] in
                        guard let self, self.scanner === scanner else { return }
                        self.progress = prog
                    }
                }
                await MainActor.run { [weak self] in
                    guard let self, self.scanner === scanner else { return }
                    self.root = root
                    self.largestFiles = scanner.largestFiles
                    self.skippedDirectories = scanner.skippedDirectories
                    self.phase = .done
                }
            } catch is CancellationError {
                await MainActor.run { [weak self] in
                    guard let self, self.scanner === scanner else { return }
                    self.phase = .idle
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self, self.scanner === scanner else { return }
                    self.phase = .failed(error.localizedDescription)
                }
            }
        }
    }

    func cancel() {
        scanner?.cancel()
        scanner = nil
        scanTask = nil
        if phase == .scanning { phase = .idle }
    }

    /// Move an item to the Trash and update the tree/large-file list in place.
    /// Recoverable by design; permanent deletion is deliberately not offered.
    func trash(url: URL, size: UInt64, fileCount: Int) {
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            objectWillChange.send()   // DiskItem is a reference type; signal manually
            root?.didRemove(url: url, size: size, fileCount: fileCount)
            let prefix = url.path + "/"
            largestFiles.removeAll { $0.url == url || $0.url.path.hasPrefix(prefix) }
            volume = VolumeInfo.containing(url.deletingLastPathComponent()) ?? volume
        } catch {
            trashError = error.localizedDescription
        }
    }
}
