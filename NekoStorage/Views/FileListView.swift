import SwiftUI

/// Reusable largest-files list with multi-select (checkbox) mode.
struct FileListView: View {
    var files: [ScannedFile]
    @Binding var selection: Set<String>
    @Binding var selectMode: Bool
    var emptyText: String = "No files found. Run a scan first."
    @State private var detailFile: ScannedFile?

    private var selectedFiles: [ScannedFile] {
        files.filter { selection.contains($0.id) }
    }
    private var selectedBytes: Int64 {
        selectedFiles.reduce(0) { $0 + $1.size }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Largest files (\(files.count))")
                    .font(.headline).foregroundStyle(.white)
                    .accessibilityIdentifier("fileList.header")
                Spacer()
                if !files.isEmpty {
                    Button(selectMode ? "Done" : "Select") {
                        selectMode.toggle()
                        if !selectMode { selection.removeAll() }
                    }
                    .font(.subheadline).fontWeight(.semibold)
                    .foregroundStyle(NekoTheme.accent)
                    .accessibilityIdentifier("fileList.selectToggle")
                }
            }

            if selectMode && !files.isEmpty {
                HStack(spacing: 10) {
                    Button("Select All") {
                        selection = Set(files.filter { $0.deletable }.map { $0.id })
                    }
                    .font(.caption).fontWeight(.semibold)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Color.white.opacity(0.12), in: Capsule())
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("fileList.selectAll")
                    Button("Deselect") { selection.removeAll() }
                        .font(.caption).fontWeight(.semibold)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Color.white.opacity(0.12), in: Capsule())
                        .foregroundStyle(.white)
                        .accessibilityIdentifier("fileList.deselect")
                    Spacer()
                    Text("\(selection.count) selected - \(Fmt.bytes(selectedBytes))")
                        .font(.caption).foregroundStyle(.white.opacity(0.8))
                }
                Text("Only deletable files can be selected. App bundle and protected Library files are locked.")
                    .font(.caption2).foregroundStyle(.white.opacity(0.55))
            }

            if files.isEmpty {
                Text(emptyText)
                    .font(.subheadline).foregroundStyle(.white.opacity(0.65))
                    .accessibilityIdentifier("fileList.empty")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            } else {
                ForEach(files) { file in
                    fileRow(file)
                    if file.id != files.last?.id {
                        Divider().background(Color.white.opacity(0.10))
                    }
                }
            }
        }
        .sheet(item: $detailFile) { file in
            FileDetailView(file: file)
        }
    }

    @ViewBuilder
    private func fileRow(_ file: ScannedFile) -> some View {
        Button {
            if selectMode {
                guard file.deletable else { return }
                if selection.contains(file.id) { selection.remove(file.id) }
                else { selection.insert(file.id) }
            } else {
                detailFile = file
            }
        } label: {
            HStack(spacing: 12) {
                if selectMode {
                    Image(systemName: !file.deletable ? "lock.fill"
                          : selection.contains(file.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(!file.deletable ? Color.gray
                                         : selection.contains(file.id) ? NekoTheme.danger : .white.opacity(0.6))
                }
                Image(systemName: file.category.symbol)
                    .foregroundStyle(NekoTheme.accent)
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 2) {
                    Text(file.name)
                        .font(.subheadline).fontWeight(.semibold)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("[\(file.area)] \(file.relativePath)")
                        .font(.caption2).foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                    Text("Modified \(Fmt.date(file.modified))")
                        .font(.caption2).foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Fmt.bytes(file.size))
                        .font(.subheadline).fontWeight(.bold).foregroundStyle(.white)
                    Text(file.ext.isEmpty ? file.category.rawValue : ".\(file.ext)")
                        .font(.caption2).foregroundStyle(.white.opacity(0.55))
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .opacity(selectMode && !file.deletable ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("fileRow.\(file.name)")
    }
}

struct FileDetailView: View {
    var file: ScannedFile
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 10) {
                                SectionTitle(symbol: file.category.symbol, title: file.name,
                                             identifier: "fileDetail.title")
                                StatRow(label: "Size", value: Fmt.exactBytes(file.size))
                                StatRow(label: "Area", value: file.area)
                                StatRow(label: "Category", value: file.category.rawValue)
                                StatRow(label: "Type / extension",
                                        value: file.ext.isEmpty ? "None" : ".\(file.ext)")
                                StatRow(label: "Modified", value: Fmt.date(file.modified))
                                StatRow(label: "Deletable here",
                                        value: file.deletable ? "Yes (Force Delete)" : "No - protected")
                                Divider().background(Color.white.opacity(0.15))
                                Text("Relative path").font(.caption)
                                    .foregroundStyle(.white.opacity(0.6))
                                Text(file.relativePath).font(.caption).foregroundStyle(.white)
                                    .textSelection(.enabled)
                                Text("Full path").font(.caption)
                                    .foregroundStyle(.white.opacity(0.6))
                                Text(file.path).font(.caption2).foregroundStyle(.white.opacity(0.8))
                                    .textSelection(.enabled)
                            }
                        }
                        PrimaryButton(title: "Done", symbol: "checkmark", identifier: "fileDetail.done") { dismiss() }
                    }
                    .padding()
                }
            }
            .navigationTitle("File Detail")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }
}

/// Category totals with proportional bars.
struct CategoryListView: View {
    var categories: [CategoryTotal]
    var totalBytes: Int64
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("By category").font(.headline).foregroundStyle(.white)
            if categories.isEmpty {
                Text("No category data yet. Run a scan first.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.65))
            }
            ForEach(categories) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Image(systemName: entry.category.symbol)
                            .foregroundStyle(NekoTheme.accent).frame(width: 22)
                        Text(entry.category.rawValue).foregroundStyle(.white)
                        Text("(\(entry.fileCount) files)")
                            .font(.caption).foregroundStyle(.white.opacity(0.55))
                        Spacer()
                        Text(Fmt.bytes(entry.bytes)).fontWeight(.semibold).foregroundStyle(.white)
                        Text(Fmt.percent(entry.bytes, of: totalBytes))
                            .font(.caption).foregroundStyle(.white.opacity(0.6))
                            .frame(width: 52, alignment: .trailing)
                    }
                    .font(.subheadline)
                    StorageBar(fraction: totalBytes > 0 ? Double(entry.bytes) / Double(totalBytes) : 0)
                        .frame(height: 8)
                }
            }
        }
    }
}
