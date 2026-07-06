import SwiftUI
import AppKit
import MemManagerKit

/// Space Lens-style disk usage panel: scan a location, drill into the biggest
/// folders, and move things to the Trash (never permanent deletion).
struct SpaceView: View {
    @ObservedObject var model: DiskScanModel
    @State private var drillPath: [DiskItem] = []
    @State private var mode: Mode = .folders
    @State private var pendingTrash: TrashCandidate?

    enum Mode: String, CaseIterable, Identifiable {
        case folders = "Folders"
        case largest = "Largest Files"
        var id: String { rawValue }
    }

    struct TrashCandidate: Identifiable {
        let url: URL
        let size: UInt64
        let fileCount: Int
        var id: URL { url }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(20)
            Divider()
            content
        }
        .navigationTitle("Disk Space")
        .onChange(of: model.phase) { phase in
            if phase == .scanning { drillPath = [] }
        }
        .confirmationDialog(
            trashDialogTitle,
            isPresented: Binding(
                get: { pendingTrash != nil },
                set: { if !$0 { pendingTrash = nil } }
            )
        ) {
            Button("Move to Trash", role: .destructive) {
                if let c = pendingTrash {
                    model.trash(url: c.url, size: c.size, fileCount: c.fileCount)
                }
                pendingTrash = nil
            }
            Button("Cancel", role: .cancel) { pendingTrash = nil }
        } message: {
            Text("It stays recoverable in the Trash until you empty it.")
        }
        .alert("Couldn't Move to Trash", isPresented: Binding(
            get: { model.trashError != nil },
            set: { if !$0 { model.trashError = nil } }
        )) {
            Button("OK") { model.trashError = nil }
        } message: {
            Text(model.trashError ?? "")
        }
    }

    private var trashDialogTitle: String {
        guard let c = pendingTrash else { return "" }
        return "Move “\(c.url.lastPathComponent)” (\(ByteFormat.disk(c.size))) to the Trash?"
    }

    // MARK: - Header (volume gauge + scan controls)

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Startup Disk").font(.subheadline).foregroundStyle(.secondary)
                    if let v = model.volume {
                        Text("\(ByteFormat.disk(v.used)) used of \(ByteFormat.disk(v.total))")
                            .font(.title3.weight(.semibold))
                        Text("\(ByteFormat.disk(v.available)) available")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                scanControls
            }
            if let v = model.volume {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.green.opacity(0.25))
                        Capsule()
                            .fill(v.usedFraction > 0.9 ? Color.red : Color.accentColor)
                            .frame(width: max(4, geo.size.width * v.usedFraction))
                    }
                }
                .frame(height: 8)
            }
        }
    }

    @ViewBuilder
    private var scanControls: some View {
        if model.phase == .scanning {
            Button("Stop", role: .cancel) { model.cancel() }
        } else {
            Menu {
                Button("Home Folder") { model.scan(FileManager.default.homeDirectoryForCurrentUser) }
                Button("Applications") { model.scan(URL(fileURLWithPath: "/Applications")) }
                Button("Entire Disk") { model.scan(URL(fileURLWithPath: "/")) }
                Divider()
                Button("Choose Folder…") { chooseFolder() }
            } label: {
                Label(model.root == nil ? "Scan" : "Scan Again", systemImage: "magnifyingglass")
            }
            .menuStyle(.borderedButton)
            .fixedSize()
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Scan"
        if panel.runModal() == .OK, let url = panel.url {
            model.scan(url)
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .idle:
            emptyState(
                symbol: "internaldrive",
                title: "See what's taking up space",
                caption: "Scan a folder to break it down by size, like Space Lens. Nothing is deleted without asking — removals go to the Trash.")
        case .scanning:
            scanningState
        case .failed(let message):
            emptyState(symbol: "exclamationmark.triangle", title: "Scan failed", caption: message)
        case .done:
            resultsView
        }
    }

    private func emptyState(symbol: String, title: String, caption: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 42))
                .foregroundStyle(.secondary)
            Text(title).font(.title3.weight(.semibold))
            Text(caption)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }

    private var scanningState: some View {
        VStack(spacing: 12) {
            ProgressView()
            if let p = model.progress {
                Text("\(p.filesScanned.formatted()) files · \(ByteFormat.disk(p.bytesScanned))")
                    .font(.body.monospacedDigit())
                Text(p.currentDirectory)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 420)
            } else {
                Text("Scanning…").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }

    @ViewBuilder
    private var resultsView: some View {
        if let root = model.root {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Picker("", selection: $mode) {
                        ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    Spacer()
                    if model.skippedDirectories > 0 {
                        Label("\(model.skippedDirectories) folders unreadable — grant Full Disk Access to include them",
                              systemImage: "lock")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)

                switch mode {
                case .folders: folderBrowser(root: root)
                case .largest: largestFilesList
                }
            }
        }
    }

    // MARK: - Folder drill-down

    private var currentNode: DiskItem? { drillPath.last ?? model.root }

    private func folderBrowser(root: DiskItem) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            breadcrumb(root: root)
                .padding(.horizontal, 20)
                .padding(.bottom, 6)
            Divider()
            if let node = currentNode {
                if node.children.isEmpty {
                    emptyState(
                        symbol: "tray",
                        title: "Nothing over 1 MB in here",
                        caption: "Smaller items are counted in the folder total but not listed individually.")
                } else {
                    itemList(node.children)
                }
            }
        }
    }

    private func breadcrumb(root: DiskItem) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                crumbButton(for: root, isLast: drillPath.isEmpty) { drillPath = [] }
                ForEach(Array(drillPath.enumerated()), id: \.element.id) { index, item in
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    crumbButton(for: item, isLast: index == drillPath.count - 1) {
                        drillPath = Array(drillPath.prefix(index + 1))
                    }
                }
            }
        }
    }

    private func crumbButton(for item: DiskItem, isLast: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(item.name.isEmpty ? item.url.path : item.name)
                .font(.callout.weight(isLast ? .semibold : .regular))
                .foregroundStyle(isLast ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
        }
        .buttonStyle(.plain)
    }

    private func itemList(_ items: [DiskItem]) -> some View {
        let maxSize = items.first?.size ?? 1
        return List(items) { item in
            DiskItemRow(item: item, fraction: maxSize == 0 ? 0 : Double(item.size) / Double(maxSize))
                .contentShape(Rectangle())
                .onTapGesture {
                    if item.isDirectory { drillPath.append(item) }
                }
                .contextMenu {
                    rowActions(url: item.url, size: item.size, fileCount: item.fileCount)
                }
        }
        .listStyle(.inset)
    }

    // MARK: - Largest files

    @ViewBuilder
    private var largestFilesList: some View {
        if model.largestFiles.isEmpty {
            emptyState(
                symbol: "doc",
                title: "No files over 50 MB",
                caption: "Files at least 50 MB in the scanned location would be listed here.")
        } else {
            let maxSize = model.largestFiles.first?.size ?? 1
            List(model.largestFiles) { file in
                LargeFileRow(file: file, fraction: maxSize == 0 ? 0 : Double(file.size) / Double(maxSize))
                    .contextMenu {
                        rowActions(url: file.url, size: file.size, fileCount: 1)
                    }
            }
            .listStyle(.inset)
        }
    }

    // MARK: - Shared row actions

    @ViewBuilder
    private func rowActions(url: URL, size: UInt64, fileCount: Int) -> some View {
        Button("Reveal in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
        Divider()
        Button("Move to Trash…", role: .destructive) {
            pendingTrash = TrashCandidate(url: url, size: size, fileCount: fileCount)
        }
    }
}

// MARK: - Rows

private struct DiskItemRow: View {
    let item: DiskItem
    let fraction: Double

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable()
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).lineLimit(1)
                if item.isDirectory {
                    Text("\(item.fileCount.formatted()) files")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            SizeBar(fraction: fraction)
            Text(ByteFormat.disk(item.size))
                .font(.callout.monospacedDigit())
                .frame(width: 76, alignment: .trailing)
            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .opacity(item.isDirectory && !item.children.isEmpty ? 1 : 0)
        }
        .padding(.vertical, 2)
    }
}

private struct LargeFileRow: View {
    let file: LargeFile
    let fraction: Double

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: file.url.path))
                .resizable()
                .frame(width: 20, height: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(file.url.lastPathComponent).lineLimit(1)
                Text(file.url.deletingLastPathComponent().path)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            SizeBar(fraction: fraction)
            Text(ByteFormat.disk(file.size))
                .font(.callout.monospacedDigit())
                .frame(width: 76, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }
}

private struct SizeBar: View {
    let fraction: Double

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.secondary.opacity(0.15))
            Capsule()
                .fill(Color.accentColor.opacity(0.8))
                .frame(width: max(3, 120 * fraction))
        }
        .frame(width: 120, height: 6)
    }
}
