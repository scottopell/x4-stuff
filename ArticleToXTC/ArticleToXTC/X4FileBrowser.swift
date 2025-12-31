//
//  X4FileBrowser.swift
//  ArticleToXTC
//
//  Native macOS file browser for the X4 e-reader
//

#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers
import AppKit

struct X4FileBrowser: View {
    @ObservedObject var device: X4Device

    @State private var currentPath: String = "/"
    @State private var files: [FileEntry] = []
    @State private var selection: Set<FileEntry.ID> = []
    @State private var sortOrder = [KeyPathComparator(\FileEntry.name)]

    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showDeleteAlert = false
    @State private var dragOver = false

    var body: some View {
        VStack(spacing: 0) {
            if device.isConnected {
                fileTable
            } else {
                disconnectedView
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .toolbar {
            toolbarContent
        }
        .navigationTitle(currentPath)
        .navigationSubtitle(navigationSubtitle)
        .onAppear {
            if device.isConnected && files.isEmpty {
                Task { await loadDirectory() }
            }
        }
        .alert("Delete \(selection.count) item(s)?", isPresented: $showDeleteAlert) {
            Button("Delete", role: .destructive) {
                Task { await deleteSelected() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone.")
        }
        .onDrop(of: [.fileURL], isTargeted: $dragOver) { providers in
            handleDrop(providers)
            return true
        }
        .overlay {
            if dragOver {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.accentColor, lineWidth: 3)
                    .background(Color.accentColor.opacity(0.1))
                    .padding(4)
            }
        }
    }

    // MARK: - File Table

    private var fileTable: some View {
        Table(files, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Name", value: \.name) { file in
                HStack(spacing: 6) {
                    Image(systemName: file.icon)
                        .foregroundColor(file.isDirectory ? .accentColor : .secondary)
                        .frame(width: 16)
                    Text(file.name)
                        .lineLimit(1)
                }
            }
            .width(min: 200)

            TableColumn("Size", value: \.size) { file in
                Text(file.formattedSize)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(80)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .contextMenu(forSelectionType: FileEntry.ID.self) { items in
            contextMenuContent(for: items)
        } primaryAction: { items in
            handlePrimaryAction(for: items)
        }
        .onCopyCommand {
            guard !selection.isEmpty else { return [] }
            let names = selectedFiles.map { $0.name }.joined(separator: "\n")
            return [NSItemProvider(object: names as NSString)]
        }
        .onChange(of: sortOrder) { _, newOrder in
            files.sort(using: newOrder)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button(action: navigateUp) {
                Image(systemName: "chevron.left")
            }
            .disabled(currentPath == "/")
            .help("Go to parent folder")

            TextField("IP Address", text: $device.host)
                .textFieldStyle(.roundedBorder)
                .frame(width: 120)
                .onSubmit {
                    Task { await connect() }
                }

            Circle()
                .fill(device.isConnected ? Color.green : Color.red)
                .frame(width: 8, height: 8)
        }

        ToolbarItemGroup(placement: .primaryAction) {
            if isLoading {
                ProgressView()
                    .scaleEffect(0.6)
            }

            Button(action: { Task { await connect() } }) {
                Image(systemName: "arrow.clockwise")
            }
            .help("Refresh")
            .keyboardShortcut("r", modifiers: .command)

            Button(action: uploadFiles) {
                Image(systemName: "plus")
            }
            .help("Upload files")
            .keyboardShortcut("o", modifiers: .command)

            Button(action: downloadSelected) {
                Image(systemName: "arrow.down.circle")
            }
            .disabled(selection.isEmpty || selectedFiles.contains { $0.isDirectory })
            .help("Download selected")

            Button(action: { showDeleteAlert = true }) {
                Image(systemName: "trash")
            }
            .disabled(selection.isEmpty)
            .help("Delete selected")
            .keyboardShortcut(.delete, modifiers: [])
        }
    }

    // MARK: - Context Menu

    @ViewBuilder
    private func contextMenuContent(for items: Set<FileEntry.ID>) -> some View {
        let selectedEntries = files.filter { items.contains($0.id) }

        if selectedEntries.count == 1, let file = selectedEntries.first {
            if file.isDirectory {
                Button("Open") {
                    navigateTo(file.path)
                }
            } else {
                Button("Download") {
                    downloadFile(file)
                }
            }
            Divider()
        }

        if !selectedEntries.isEmpty {
            Button("Copy Name") {
                selection = Set(items)
                copyNames()
            }
            Button("Copy Path") {
                selection = Set(items)
                copyPaths()
            }
            Divider()
            Button("Delete", role: .destructive) {
                selection = Set(items)
                showDeleteAlert = true
            }
        }
    }

    // MARK: - Disconnected View

    private var disconnectedView: some View {
        VStack(spacing: 16) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 48))
                .foregroundColor(.secondary)

            Text("Not Connected")
                .font(.headline)

            if let error = device.connectionError ?? errorMessage {
                Text(error)
                    .font(.callout)
                    .foregroundColor(.red)
            } else {
                Text("Put your X4 in Upload mode, then click Refresh")
                    .font(.callout)
                    .foregroundColor(.secondary)
            }

            Button("Connect") {
                Task { await connect() }
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Computed Properties

    private var navigationSubtitle: String {
        if let storage = device.storageInfo {
            return "\(storage.formattedFree) free"
        }
        return device.isConnected ? "Connected" : "Not connected"
    }

    private var selectedFiles: [FileEntry] {
        files.filter { selection.contains($0.id) }
    }

    // MARK: - Clipboard

    private func copyNames() {
        let names = selectedFiles.map { $0.name }.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(names, forType: .string)
    }

    private func copyPaths() {
        let paths = selectedFiles.map { $0.path }.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(paths, forType: .string)
    }

    // MARK: - Actions

    private func connect() async {
        isLoading = true
        errorMessage = nil

        let connected = await device.checkConnection()
        if connected {
            await loadDirectory()
        }

        isLoading = false
    }

    private func loadDirectory() async {
        isLoading = true
        errorMessage = nil

        do {
            files = try await device.listDirectory(currentPath)
            files.sort(using: sortOrder)
            selection = []
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    private func navigateTo(_ path: String) {
        currentPath = path
        Task { await loadDirectory() }
    }

    private func navigateUp() {
        guard currentPath != "/" else { return }
        let components = currentPath.split(separator: "/")
        if components.count <= 1 {
            currentPath = "/"
        } else {
            currentPath = "/" + components.dropLast().joined(separator: "/")
        }
        Task { await loadDirectory() }
    }

    private func handlePrimaryAction(for items: Set<FileEntry.ID>) {
        guard let id = items.first,
              let file = files.first(where: { $0.id == id }) else { return }

        if file.isDirectory {
            navigateTo(file.path)
        } else {
            downloadFile(file)
        }
    }

    private func uploadFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.message = "Select files to upload to \(currentPath)"

        if panel.runModal() == .OK {
            Task {
                isLoading = true
                for url in panel.urls {
                    do {
                        let data = try Data(contentsOf: url)
                        try await device.upload(data: data, filename: url.lastPathComponent, path: currentPath)
                    } catch {
                        errorMessage = "Failed to upload \(url.lastPathComponent): \(error.localizedDescription)"
                        break
                    }
                }
                await loadDirectory()
                isLoading = false
            }
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) {
        Task {
            isLoading = true
            for provider in providers {
                if let url = try? await provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) as? URL {
                    do {
                        let data = try Data(contentsOf: url)
                        try await device.upload(data: data, filename: url.lastPathComponent, path: currentPath)
                    } catch {
                        errorMessage = "Failed to upload \(url.lastPathComponent)"
                    }
                }
            }
            await loadDirectory()
            isLoading = false
        }
    }

    private func downloadSelected() {
        for file in selectedFiles where !file.isDirectory {
            downloadFile(file)
        }
    }

    private func downloadFile(_ file: FileEntry) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = file.name

        if panel.runModal() == .OK, let url = panel.url {
            Task {
                isLoading = true
                do {
                    let data = try await device.downloadFile(path: file.path)
                    try data.write(to: url)
                } catch {
                    errorMessage = "Download failed: \(error.localizedDescription)"
                }
                isLoading = false
            }
        }
    }

    private func deleteSelected() async {
        isLoading = true
        for file in selectedFiles {
            do {
                try await device.deleteFile(path: file.path, isDirectory: file.isDirectory)
            } catch {
                errorMessage = "Failed to delete \(file.name): \(error.localizedDescription)"
                break
            }
        }
        await loadDirectory()
        isLoading = false
    }
}

#Preview {
    NavigationStack {
        X4FileBrowser(device: X4Device())
    }
    .frame(width: 500, height: 400)
}
#endif // os(macOS)
