import SwiftUI
import UIKit

struct DashboardView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        header
                        deviceCard
                        allAppsTruthCard
                        quickCards
                        limitsCard
                    }
                    .padding()
                    .frame(maxWidth: 900)
                }
            }
            .navigationTitle("Neko Storage")
            .navigationBarTitleDisplayMode(.large)
            .task {
                if state.device.scannedAt == nil {
                    await state.refreshAll()
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "cat.fill")
                .font(.system(size: 34))
                .foregroundStyle(NekoTheme.accent)
                .frame(width: 62, height: 62)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
            VStack(alignment: .leading, spacing: 3) {
                Text("What is eating your storage?")
                    .font(.title3).fontWeight(.bold).foregroundStyle(.white)
                    .accessibilityIdentifier("dashboard.header")
                Text("Honest scan: device totals, this app's sandbox, any folder you pick, and Photos.")
                    .font(.caption).foregroundStyle(.white.opacity(0.7))
            }
            Spacer()
        }
    }

    private var deviceCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(symbol: "internaldrive", title: "Device Storage",
                             subtitle: state.device.scannedAt.map { "Last scan \(Fmt.date($0))" } ?? "Not scanned yet",
                             identifier: "dashboard.deviceStorage")
                HStack(alignment: .firstTextBaseline) {
                    Text(Fmt.bytes(state.device.free))
                        .font(.system(size: 36, weight: .bold)).foregroundStyle(.white)
                    Text("free").foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Text(Fmt.percent(state.device.used, of: state.device.totalCapacity) + " used")
                        .font(.headline).foregroundStyle(NekoTheme.accent)
                }
                StorageBar(fraction: state.device.usedFraction)
                StatRow(label: "Total capacity", value: Fmt.exactBytes(state.device.totalCapacity),
                        identifier: "dashboard.totalCapacity")
                StatRow(label: "Used", value: Fmt.exactBytes(state.device.used))
                StatRow(label: "Free (important usage)", value: Fmt.exactBytes(state.device.free),
                        identifier: "dashboard.freeSpace")
                if state.device.availableCapacity > 0 {
                    StatRow(label: "Free (standard)", value: Fmt.exactBytes(state.device.availableCapacity))
                }
                PrimaryButton(title: "Rescan Device + Sandbox", symbol: "arrow.clockwise",
                              isBusy: state.isScanningSandbox || state.isScanningDevice,
                              identifier: "dashboard.rescan") {
                    Task { await state.refreshAll() }
                }
                StatusLine(text: state.sandboxProgress)
            }
        }
    }

    private var allAppsTruthCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(symbol: "app.badge.checkmark", title: "All Apps - The Honest Truth",
                             subtitle: "Read this first")
                Text("iOS does not let any sideloaded app list other apps or their data sizes. "
                     + "No storage-cleaner app on iPad can do that without a jailbreak - if an app claims it can, it is guessing.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.9))
                Text("The only complete per-app list is built into iOS:")
                    .font(.subheadline).fontWeight(.semibold).foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 6) {
                    step(1, "Open Settings")
                    step(2, "Tap General")
                    step(3, "Tap iPad Storage")
                    step(4, "Wait for the list - every app shows App Size + Documents & Data, biggest first")
                    step(5, "Tap an app there to Offload App or Delete App")
                }
                GhostButton(title: "Open This App's Settings", symbol: "gearshape") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                Text("That button opens Neko Storage's own Settings page (iOS does not allow apps to jump straight to iPad Storage). From there, go back and follow the steps above.")
                    .font(.caption).foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(number)")
                .font(.caption).fontWeight(.bold).foregroundStyle(.black)
                .frame(width: 22, height: 22)
                .background(NekoTheme.accent, in: Circle())
            Text(text).font(.subheadline).foregroundStyle(.white.opacity(0.9))
            Spacer()
        }
    }

    private var quickCards: some View {
        VStack(spacing: 16) {
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(symbol: "folder.fill", title: "My App Sandbox",
                                 subtitle: "Tab: Sandbox")
                    if let sandbox = state.sandbox {
                        StatRow(label: "Sandbox total", value: Fmt.bytes(sandbox.totalBytes))
                        StatRow(label: "App bundle", value: Fmt.bytes(sandbox.bundleBytes))
                        StatRow(label: "Files", value: "\(sandbox.fileCount)")
                    } else {
                        Text("Not scanned yet.").foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(symbol: "photo.on.rectangle.angled", title: "Photos",
                                 subtitle: "Tab: Photos - estimated sizes")
                    if let photos = state.photos {
                        StatRow(label: "Photos / Videos",
                                value: "\(photos.photoCount) / \(photos.videoCount)")
                        StatRow(label: "Estimated total", value: Fmt.bytes(photos.estimatedBytes))
                    } else {
                        Text("Not scanned yet. Open the Photos tab and tap Scan Photos.")
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle(symbol: "externaldrive.fill", title: "Picked Folder",
                                 subtitle: "Tab: Folder")
                    if let folder = state.folder {
                        StatRow(label: folder.folderName, value: Fmt.bytes(folder.totalBytes))
                        StatRow(label: "Files / Folders",
                                value: "\(folder.fileCount) / \(folder.folderCount)")
                    } else if let name = state.rememberedFolderName {
                        Text("Remembered folder: \(name). Open the Folder tab and tap Rescan Folder.")
                            .foregroundStyle(.white.opacity(0.7))
                    } else {
                        Text("No folder picked yet. Open the Folder tab and tap Pick Folder.")
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
            }
        }
    }

    private var limitsCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(symbol: "lock.shield", title: "Force Delete Limits",
                             subtitle: "What Force Delete can and cannot do")
                Text("Force Delete in this app can delete: this app's own Documents / Caches / Temporary files, "
                     + "files inside a folder you picked (if that folder is writable), and Photos items you select.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.9))
                Text("It cannot force delete other apps, their data, or system files. iOS sandbox blocks that for every sideloaded app. "
                     + "To remove another app: long-press its icon > Remove App > Delete App, or Settings > General > iPad Storage > app > Delete App.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.9))
            }
        }
    }
}
