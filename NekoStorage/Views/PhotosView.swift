import SwiftUI
import Photos
import UIKit

struct PhotosView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.openURL) private var openURL
    @State private var selection: Set<String> = []
    @State private var selectMode = false
    @State private var showForceDeleteConfirm = false
    @State private var deleteResult: DeleteResult?

    private var selectedAssets: [PhotoAssetInfo] {
        (state.photos?.largest ?? []).filter { selection.contains($0.id) }
    }
    private var selectedBytes: Int64 { selectedAssets.reduce(0) { $0 + $1.estimatedBytes } }

    var body: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        permissionCard
                        if let photos = state.photos {
                            summaryCard(photos)
                            yearsCard(photos)
                            largestCard(photos)
                            if selectMode {
                                DangerButton(
                                    title: "Force Delete \(selection.count) Items - est. \(Fmt.bytes(selectedBytes))",
                                    isBusy: state.isDeleting,
                                    isEnabled: !selection.isEmpty,
                                    identifier: "photos.forceDelete") {
                                    showForceDeleteConfirm = true
                                }
                                StatusLine(text: state.deleteProgressText)
                                Text("iOS will show ONE system confirmation prompt - no app can bypass it. "
                                     + "Deleted items go to Photos > Albums > Recently Deleted for 30 days; "
                                     + "storage is only fully reclaimed after you empty Recently Deleted in the Photos app.")
                                    .font(.caption).foregroundStyle(.orange)
                            }
                        }
                    }
                    .padding()
                    .frame(maxWidth: 900)
                }
            }
            .navigationTitle("Photos Analysis")
            .onAppear { state.photosAuthStatus = PhotosEngine.authorizationStatus }
            .confirmationDialog("Force Delete Selected Photos?",
                                isPresented: $showForceDeleteConfirm, titleVisibility: .visible) {
                Button("Force Delete \(selection.count) Items", role: .destructive) {
                    let assets = selectedAssets
                    Task {
                        deleteResult = await state.forceDeletePhotos(assets)
                        selection.removeAll()
                        selectMode = false
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Force delete \(selection.count) selected items (est. \(Fmt.bytes(selectedBytes))) from Photos?\n\n"
                     + "iOS will ask once more with its own system prompt - that prompt cannot be bypassed. "
                     + "Deleted items stay in Photos > Albums > Recently Deleted for 30 days, and storage is only "
                     + "fully reclaimed after you empty Recently Deleted there. This is not a permanent erase.")
            }
            .sheet(item: Binding(
                get: { deleteResult.map { IdentifiedResult(result: $0) } },
                set: { deleteResult = $0?.result })) { identified in
                DeleteResultView(result: identified.result)
            }
        }
    }

    private var permissionCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(symbol: "photo.on.rectangle.angled", title: "Photo Library",
                             subtitle: "Counts, estimated sizes, largest items - sizes are labeled estimated",
                             identifier: "photos.header")
                switch state.photosAuthStatus {
                case .authorized:
                    Text("Full Photos access granted.").foregroundStyle(.green)
                case .limited:
                    Text("Limited Photos access: only the photos you selected are visible to this app, "
                         + "so totals below cover selected items only. To allow all: Settings > Privacy & Security > Photos > Neko Storage > All Photos.")
                        .font(.subheadline).foregroundStyle(.orange)
                case .denied, .restricted:
                    Text("Photos access is denied, so the library cannot be scanned. "
                         + "To allow it: Settings > Privacy & Security > Photos > Neko Storage > All Photos. "
                         + "Or open this app's Settings page below, then tap Photos.")
                        .font(.subheadline).foregroundStyle(.orange)
                    GhostButton(title: "Open This App's Settings", symbol: "gearshape") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                case .notDetermined:
                    Text("Tap Scan Photos and iOS will ask for Photos permission. "
                         + "Neko Storage only reads sizes on this device - nothing is uploaded, there is no network code.")
                        .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                @unknown default:
                    Text("Unknown Photos permission state.").foregroundStyle(.orange)
                }
                PrimaryButton(title: "Scan Photos", symbol: "magnifyingglass",
                              isBusy: state.isScanningPhotos,
                              identifier: "photos.scan") {
                    Task { await state.scanPhotos(requestIfNeeded: true) }
                }
                StatusLine(text: state.photosProgress)
                StatusLine(text: state.photosStatus)
            }
        }
    }

    private func summaryCard(_ photos: PhotosReport) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(symbol: "chart.bar.fill", title: "Library Totals",
                             subtitle: "Last scan \(Fmt.date(photos.scannedAt)) - estimated sizes",
                             identifier: "photos.libraryTotals")
                StatRow(label: "Photos", value: "\(photos.photoCount)", identifier: "photos.photoCount")
                StatRow(label: "Videos", value: "\(photos.videoCount)", identifier: "photos.videoCount")
                StatRow(label: "Estimated total", value: Fmt.exactBytes(photos.estimatedBytes))
                if photos.limitedAccess {
                    Text("Limited access: totals cover only items you allowed this app to see.")
                        .font(.caption).foregroundStyle(.orange)
                }
                Text("Why estimated? iOS does not publish exact per-asset file sizes through a public API, "
                     + "so Neko Storage sums each asset's resource sizes and labels the result estimated.")
                    .font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private func yearsCard(_ photos: PhotosReport) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(symbol: "calendar", title: "By Year",
                             subtitle: "Estimated size per year")
                if photos.byYear.isEmpty {
                    Text("No dated items found.").foregroundStyle(.white.opacity(0.7))
                }
                ForEach(photos.byYear) { year in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(String(year.year)).fontWeight(.semibold).foregroundStyle(.white)
                            Text("(\(year.count) items)")
                                .font(.caption).foregroundStyle(.white.opacity(0.55))
                            Spacer()
                            Text("est. \(Fmt.bytes(year.bytes))")
                                .fontWeight(.semibold).foregroundStyle(.white)
                        }
                        .font(.subheadline)
                        StorageBar(fraction: photos.estimatedBytes > 0
                                   ? Double(year.bytes) / Double(photos.estimatedBytes) : 0)
                            .frame(height: 8)
                    }
                }
            }
        }
    }

    private func largestCard(_ photos: PhotosReport) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Largest items (\(photos.largest.count))")
                        .font(.headline).foregroundStyle(.white)
                        .accessibilityIdentifier("photos.largestHeader")
                    Spacer()
                    if !photos.largest.isEmpty {
                        Button(selectMode ? "Done" : "Select") {
                            selectMode.toggle()
                            if !selectMode { selection.removeAll() }
                        }
                        .font(.subheadline).fontWeight(.semibold)
                        .foregroundStyle(NekoTheme.accent)
                        .accessibilityIdentifier("photos.selectToggle")
                    }
                }
                if selectMode && !photos.largest.isEmpty {
                    HStack(spacing: 10) {
                        Button("Select All") {
                            selection = Set(photos.largest.map { $0.id })
                        }
                        .font(.caption).fontWeight(.semibold)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Color.white.opacity(0.12), in: Capsule())
                        .foregroundStyle(.white)
                        Button("Deselect") { selection.removeAll() }
                            .font(.caption).fontWeight(.semibold)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Color.white.opacity(0.12), in: Capsule())
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(selection.count) selected - est. \(Fmt.bytes(selectedBytes))")
                            .font(.caption).foregroundStyle(.white.opacity(0.8))
                    }
                }
                if photos.largest.isEmpty {
                    Text("No photos or videos found (or none allowed under Limited access).")
                        .foregroundStyle(.white.opacity(0.7))
                }
                ForEach(Array(photos.largest.enumerated()), id: \.element.id) { index, asset in
                    assetRow(asset)
                        .accessibilityIdentifier("photos.row.\(index)")
                    if asset.id != photos.largest.last?.id {
                        Divider().background(Color.white.opacity(0.10))
                    }
                }
                Text("To force delete: tap Select, check items, then tap the red Force Delete button below. "
                     + "You can also delete anytime in the Photos app.")
                    .font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    @ViewBuilder
    private func assetRow(_ asset: PhotoAssetInfo) -> some View {
        Button {
            guard selectMode else { return }
            if selection.contains(asset.id) { selection.remove(asset.id) }
            else { selection.insert(asset.id) }
        } label: {
            HStack(spacing: 12) {
                if selectMode {
                    Image(systemName: selection.contains(asset.id)
                          ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(selection.contains(asset.id)
                                         ? NekoTheme.danger : .white.opacity(0.6))
                }
                Image(systemName: asset.isVideo ? "video.fill" : "photo.fill")
                    .foregroundStyle(NekoTheme.accent)
                    .frame(width: 30, height: 30)
                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 2) {
                    Text(asset.isVideo ? "Video" : (asset.isScreenshot ? "Screenshot"
                         : asset.isLivePhoto ? "Live Photo" : "Photo"))
                        .font(.subheadline).fontWeight(.semibold).foregroundStyle(.white)
                    Text(Fmt.date(asset.creationDate))
                        .font(.caption2).foregroundStyle(.white.opacity(0.55))
                    Text(asset.isVideo
                         ? "\(asset.pixelWidth)x\(asset.pixelHeight) - \(durationText(asset.duration))"
                         : "\(asset.pixelWidth)x\(asset.pixelHeight)\(asset.isFavorite ? " - Favorite" : "")")
                        .font(.caption2).foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                Text("est. \(Fmt.bytes(asset.estimatedBytes))")
                    .font(.subheadline).fontWeight(.bold).foregroundStyle(.white)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func durationText(_ duration: TimeInterval) -> String {
        let total = Int(duration.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
