import SwiftUI

struct SandboxView: View {
    @EnvironmentObject var state: AppState
    @State private var selection: Set<String> = []
    @State private var selectMode = false
    @State private var showForceDeleteConfirm = false
    @State private var showForceClearConfirm = false
    @State private var showClearCachesConfirm = false
    @State private var showClearTempConfirm = false
    @State private var deleteResult: DeleteResult?

    private var selectedFiles: [ScannedFile] {
        (state.sandbox?.largestFiles ?? []).filter { selection.contains($0.id) }
    }
    private var selectedBytes: Int64 { selectedFiles.reduce(0) { $0 + $1.size } }
    private var selectedLocations: String {
        Array(Set(selectedFiles.map { $0.area })).sorted().joined(separator: ", ")
    }

    var body: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        scanCard
                        if let sandbox = state.sandbox {
                            areasCard(sandbox)
                            GlassCard {
                                CategoryListView(categories: sandbox.categories,
                                                 totalBytes: sandbox.totalBytes)
                            }
                            GlassCard {
                                FileListView(files: sandbox.largestFiles,
                                             selection: $selection,
                                             selectMode: $selectMode,
                                             emptyText: "Sandbox is empty. No files found.")
                            }
                            if selectMode {
                                DangerButton(
                                    title: "Force Delete \(selection.count) Items - \(Fmt.bytes(selectedBytes))",
                                    isBusy: state.isDeleting,
                                    isEnabled: !selection.isEmpty,
                                    identifier: "sandbox.forceDelete") {
                                    showForceDeleteConfirm = true
                                }
                                StatusLine(text: state.deleteProgressText)
                            }
                            cleanupCard
                            if !sandbox.errors.isEmpty {
                                errorsCard(sandbox.errors)
                            }
                        } else if !state.isScanningSandbox {
                            GlassCard {
                                VStack(alignment: .leading, spacing: 8) {
                                    SectionTitle(symbol: "tray", title: "Not Scanned Yet")
                                    Text("Tap Scan Sandbox to measure Documents, Library, Caches, Temporary, and the app bundle.")
                                        .foregroundStyle(.white.opacity(0.75))
                                }
                            }
                        }
                    }
                    .padding()
                    .frame(maxWidth: 900)
                }
            }
            .navigationTitle("My App Sandbox")
            .confirmationDialog("Force Delete Selected Files?",
                                isPresented: $showForceDeleteConfirm, titleVisibility: .visible) {
                Button("Force Delete \(selection.count) Items", role: .destructive) {
                    let files = selectedFiles
                    Task {
                        deleteResult = await state.forceDeleteFiles(files, section: "sandbox")
                        selection.removeAll()
                        selectMode = false
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(ForceDeleteConfirmText.message(count: selection.count,
                                                    totalBytes: selectedBytes,
                                                    locations: selectedLocations))
            }
            .confirmationDialog("Force Clear All?",
                                isPresented: $showForceClearConfirm, titleVisibility: .visible) {
                Button("Force Clear Caches + Temporary", role: .destructive) {
                    Task {
                        deleteResult = await state.forceClearCachesAndTemp()
                        selection.removeAll()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This deletes everything inside this app's Caches and Temporary folders in one batch. Documents and Library data are not touched.")
            }
            .confirmationDialog("Clear Caches?",
                                isPresented: $showClearCachesConfirm, titleVisibility: .visible) {
                Button("Clear Caches", role: .destructive) {
                    Task { deleteResult = await state.clearArea("Caches") }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Deletes the contents of this app's Library / Caches folder.")
            }
            .confirmationDialog("Clear Temporary?",
                                isPresented: $showClearTempConfirm, titleVisibility: .visible) {
                Button("Clear Temporary", role: .destructive) {
                    Task { deleteResult = await state.clearArea("Temporary") }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Deletes the contents of this app's Temporary (tmp) folder.")
            }
            .sheet(item: Binding(
                get: { deleteResult.map { IdentifiedResult(result: $0) } },
                set: { deleteResult = $0?.result })) { identified in
                DeleteResultView(result: identified.result)
            }
        }
    }

    private var scanCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(symbol: "shippingbox.fill", title: "This App Only",
                             subtitle: "Neko Storage's own sandbox - no other app can be scanned")
                if let sandbox = state.sandbox {
                    StatRow(label: "Sandbox total (Documents + Library + tmp)",
                            value: Fmt.exactBytes(sandbox.totalBytes))
                    StatRow(label: "App bundle (read-only)", value: Fmt.exactBytes(sandbox.bundleBytes))
                    StatRow(label: "Files", value: "\(sandbox.fileCount)")
                    StatRow(label: "Last scan", value: Fmt.date(sandbox.scannedAt))
                }
                PrimaryButton(title: "Scan Sandbox", symbol: "magnifyingglass",
                              isBusy: state.isScanningSandbox,
                              identifier: "sandbox.scan") {
                    Task { await state.scanSandbox() }
                }
                StatusLine(text: state.sandboxProgress)
                Text("Note: installed as a guest inside Neko Loader, this scans only its own guest container. "
                     + "Installed standalone via SideStore, it scans its own sandbox. Neither can see other apps.")
                    .font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private func areasCard(_ sandbox: SandboxReport) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(symbol: "square.grid.2x2", title: "Areas",
                             subtitle: "Caches is inside Library - counted once in the total",
                             identifier: "sandbox.areas")
                ForEach(sandbox.areas) { area in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 10) {
                            Image(systemName: area.symbol)
                                .foregroundStyle(NekoTheme.accent).frame(width: 26)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(area.name).fontWeight(.semibold).foregroundStyle(.white)
                                Text("\(area.fileCount) files - \(area.folderCount) folders")
                                    .font(.caption).foregroundStyle(.white.opacity(0.6))
                            }
                            Spacer()
                            Text(Fmt.bytes(area.bytes)).fontWeight(.bold).foregroundStyle(.white)
                        }
                        StorageBar(fraction: sandbox.totalBytes + sandbox.bundleBytes > 0
                                   ? Double(area.bytes) / Double(sandbox.totalBytes + sandbox.bundleBytes) : 0)
                            .frame(height: 8)
                    }
                }
            }
        }
    }

    private var cleanupCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(symbol: "trash", title: "Cleanup",
                             subtitle: "Only this app's Caches and Temporary - never Documents, never the bundle")
                DangerButton(title: "Force Clear All (Caches + Temporary)",
                             symbol: "flame.fill",
                             isBusy: state.isDeleting,
                             identifier: "sandbox.forceClearAll") {
                    showForceClearConfirm = true
                }
                HStack(spacing: 12) {
                    GhostButton(title: "Clear Caches", symbol: "tray.full",
                                isBusy: state.isDeleting,
                                identifier: "sandbox.clearCaches") {
                        showClearCachesConfirm = true
                    }
                    GhostButton(title: "Clear Temporary", symbol: "clock.arrow.circlepath",
                                isBusy: state.isDeleting,
                                identifier: "sandbox.clearTemporary") {
                        showClearTempConfirm = true
                    }
                }
                StatusLine(text: state.deleteProgressText)
                Text("To force delete specific files: tap Select above the Largest Files list, check the files, then tap the red Force Delete button.")
                    .font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private func errorsCard(_ errors: [String]) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(symbol: "exclamationmark.triangle", title: "Scan Warnings")
                ForEach(Array(errors.prefix(10).enumerated()), id: \.offset) { _, error in
                    Text(error).font(.caption).foregroundStyle(.orange)
                }
            }
        }
    }
}

/// Identifiable wrapper so DeleteResult can drive a sheet.
struct IdentifiedResult: Identifiable {
    var result: DeleteResult
    var id: String { result.title + "\(result.deletedCount)-\(result.freedBytes)-\(result.failures.count)" }
}
