import SwiftUI
import UniformTypeIdentifiers

struct FolderView: View {
    @EnvironmentObject var state: AppState
    @State private var showPicker = false
    @State private var pickerError = ""
    @State private var selection: Set<String> = []
    @State private var selectMode = false
    @State private var showForceDeleteConfirm = false
    @State private var deleteResult: DeleteResult?
    @State private var hashVerdicts: [String: String] = [:]
    @State private var hashingGroupID: String?

    private var selectedFiles: [ScannedFile] {
        (state.folder?.largestFiles ?? []).filter { selection.contains($0.id) }
    }
    private var selectedBytes: Int64 { selectedFiles.reduce(0) { $0 + $1.size } }

    var body: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        pickCard
                        if let folder = state.folder {
                            summaryCard(folder)
                            GlassCard {
                                CategoryListView(categories: folder.categories,
                                                 totalBytes: folder.totalBytes)
                            }
                            GlassCard {
                                FileListView(files: folder.largestFiles,
                                             selection: $selection,
                                             selectMode: $selectMode,
                                             emptyText: "This folder has no files.")
                            }
                            if selectMode {
                                DangerButton(
                                    title: "Force Delete \(selection.count) Items - \(Fmt.bytes(selectedBytes))",
                                    isBusy: state.isDeleting,
                                    isEnabled: !selection.isEmpty,
                                    identifier: "folder.forceDelete") {
                                    showForceDeleteConfirm = true
                                }
                                StatusLine(text: state.deleteProgressText)
                                Text("Force Delete works only where the picked folder is writable. "
                                     + "Read-only locations (for example some cloud folders) will fail per file and be listed in the result.")
                                    .font(.caption).foregroundStyle(.white.opacity(0.6))
                            }
                            duplicatesCard(folder)
                            if !folder.errors.isEmpty {
                                GlassCard {
                                    VStack(alignment: .leading, spacing: 8) {
                                        SectionTitle(symbol: "exclamationmark.triangle",
                                                     title: "Scan Warnings")
                                        ForEach(Array(folder.errors.prefix(10).enumerated()),
                                                id: \.offset) { _, error in
                                            Text(error).font(.caption).foregroundStyle(.orange)
                                        }
                                    }
                                }
                            }
                        } else if !state.isScanningFolder {
                            GlassCard {
                                VStack(alignment: .leading, spacing: 8) {
                                    SectionTitle(symbol: "folder.badge.questionmark",
                                                 title: "No Folder Scanned Yet")
                                    Text("Pick any folder you can access in Files - Downloads, a cloud folder, "
                                         + "or an external drive folder - and Neko Storage will measure everything inside it.")
                                        .foregroundStyle(.white.opacity(0.75))
                                }
                            }
                        }
                    }
                    .padding()
                    .frame(maxWidth: 900)
                }
            }
            .navigationTitle("Files Folder Scan")
            .fileImporter(isPresented: $showPicker,
                          allowedContentTypes: [.folder],
                          allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first {
                        pickerError = ""
                        selection.removeAll()
                        selectMode = false
                        Task { await state.pickFolder(url) }
                    }
                case .failure(let error):
                    pickerError = "Folder picker failed: \(error.localizedDescription)"
                }
            }
            .confirmationDialog("Force Delete Selected Files?",
                                isPresented: $showForceDeleteConfirm, titleVisibility: .visible) {
                Button("Force Delete \(selection.count) Items", role: .destructive) {
                    let files = selectedFiles
                    Task {
                        deleteResult = await state.forceDeleteFiles(files, section: "folder")
                        selection.removeAll()
                        selectMode = false
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(ForceDeleteConfirmText.message(
                    count: selection.count,
                    totalBytes: selectedBytes,
                    locations: state.folder.map { "picked folder \"\($0.folderName)\"" } ?? "picked folder"))
            }
            .sheet(item: Binding(
                get: { deleteResult.map { IdentifiedResult(result: $0) } },
                set: { deleteResult = $0?.result })) { identified in
                DeleteResultView(result: identified.result)
            }
        }
    }

    private var pickCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(symbol: "folder.fill", title: "Scan Any Folder You Pick",
                             subtitle: "Downloads, cloud folders, external drives - your choice in Files",
                             identifier: "folder.header")
                if let name = state.rememberedFolderName {
                    StatRow(label: "Remembered folder", value: name)
                }
                PrimaryButton(title: "Pick Folder", symbol: "folder.badge.plus",
                              isBusy: state.isScanningFolder,
                              identifier: "folder.pick") {
                    showPicker = true
                }
                if state.rememberedFolderName != nil {
                    GhostButton(title: "Rescan Remembered Folder", symbol: "arrow.clockwise",
                                isBusy: state.isScanningFolder,
                                identifier: "folder.rescan") {
                        Task { await state.rescanRememberedFolder() }
                    }
                }
                if state.isScanningFolder {
                    DangerButton(title: "Cancel Scan", symbol: "xmark.circle") {
                        state.cancelFolderScan()
                    }
                }
                StatusLine(text: state.folderProgress)
                StatusLine(text: state.folderStatus)
                StatusLine(text: pickerError)
            }
        }
    }

    private func summaryCard(_ folder: FolderReport) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(symbol: "externaldrive.fill", title: folder.folderName,
                             subtitle: folder.cancelled ? "Partial result - scan was cancelled"
                                       : "Last scan \(Fmt.date(folder.scannedAt))",
                             identifier: "folder.summary")
                StatRow(label: "Total size", value: Fmt.exactBytes(folder.totalBytes))
                StatRow(label: "Files", value: "\(folder.fileCount)")
                StatRow(label: "Folders", value: "\(folder.folderCount)")
                StatRow(label: "Duplicate candidate groups", value: "\(folder.duplicates.count)")
                Text(folder.folderPath)
                    .font(.caption2).foregroundStyle(.white.opacity(0.55))
                    .textSelection(.enabled)
            }
        }
    }

    private func duplicatesCard(_ folder: FolderReport) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(symbol: "doc.on.doc", title: "Duplicate Candidates",
                             subtitle: "Same name + same size - candidates only, not proven duplicates",
                             identifier: "folder.duplicates")
                if folder.duplicates.isEmpty {
                    Text("No duplicate candidates found in this folder.")
                        .foregroundStyle(.white.opacity(0.7))
                }
                ForEach(folder.duplicates.prefix(30)) { group in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.name).fontWeight(.semibold).foregroundStyle(.white)
                                    .lineLimit(1)
                                Text("\(group.files.count) copies - \(Fmt.bytes(group.size)) each - "
                                     + "possible waste \(Fmt.bytes(group.wastedBytes))")
                                    .font(.caption).foregroundStyle(.white.opacity(0.65))
                            }
                            Spacer()
                            Button(hashingGroupID == group.id ? "Hashing..." : "Verify SHA-256") {
                                hashingGroupID = group.id
                                Task {
                                    hashVerdicts[group.id] = await state.confirmDuplicateGroup(group)
                                    hashingGroupID = nil
                                }
                            }
                            .font(.caption).fontWeight(.semibold)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Color.white.opacity(0.12), in: Capsule())
                            .foregroundStyle(NekoTheme.accent)
                            .disabled(hashingGroupID != nil)
                            .accessibilityIdentifier("folder.verifyDuplicates")
                        }
                        ForEach(group.files) { file in
                            Text(file.relativePath)
                                .font(.caption2).foregroundStyle(.white.opacity(0.6))
                                .lineLimit(1)
                        }
                        if let verdict = hashVerdicts[group.id] {
                            Text(verdict).font(.caption).foregroundStyle(.orange)
                                .accessibilityIdentifier("folder.hashVerdict")
                        }
                    }
                    Divider().background(Color.white.opacity(0.10))
                }
                Text("SHA-256 verification runs only for files up to 256 MB each, so the app never freezes on huge files. "
                     + "To delete copies: use Select in Largest Files, or delete in the Files app.")
                    .font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        }
    }
}
