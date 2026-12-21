import SwiftUI
import UIKit

struct ReportView: View {
    @EnvironmentObject var state: AppState
    @State private var reportText = ""
    @State private var copied = false
    @State private var showShare = false

    var body: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 12) {
                                SectionTitle(symbol: "doc.text.fill", title: "Storage Report",
                                             subtitle: "Plain text: device, sandbox, folder, Photos, largest files",
                                             identifier: "report.header")
                                PrimaryButton(title: "Generate Report", symbol: "wand.and.stars",
                                              identifier: "report.generate") {
                                    reportText = state.makeReport()
                                    copied = false
                                }
                                if !reportText.isEmpty {
                                    // UIActivityViewController in a sheet: ShareLink's
                                    // popover has no anchor on iPad and may not present.
                                    Button {
                                        showShare = true
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: "square.and.arrow.up")
                                            Text("Share Report").fontWeight(.semibold)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                        .background(Color.white.opacity(0.12),
                                                    in: RoundedRectangle(cornerRadius: 14))
                                        .foregroundStyle(.white)
                                    }
                                    .accessibilityIdentifier("report.share")
                                    GhostButton(title: copied ? "Copied to Clipboard" : "Copy to Clipboard",
                                                symbol: copied ? "checkmark.circle.fill" : "doc.on.doc",
                                                identifier: "report.copy") {
                                        UIPasteboard.general.string = reportText
                                        copied = true
                                    }
                                }
                                Text("Sections you have not scanned yet are marked \"Not scanned yet\" in the report. "
                                     + "Scan Sandbox, Folder, and Photos first for a complete report.")
                                    .font(.caption).foregroundStyle(.white.opacity(0.6))
                            }
                        }
                        if !reportText.isEmpty {
                            GlassCard {
                                Text(reportText)
                                    .accessibilityIdentifier("report.text")
                                    .font(.system(.caption, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        GlassCard {
                            VStack(alignment: .leading, spacing: 10) {
                                SectionTitle(symbol: "lock.shield", title: "Privacy & Limits")
                                Text("No network code, no analytics, no accounts. Everything is measured on this device.")
                                    .font(.subheadline).foregroundStyle(.white.opacity(0.9))
                                Text("Neko Storage cannot list or delete other apps, their data, or system files - "
                                     + "iOS sandbox blocks that for every sideloaded app. Complete per-app sizes: "
                                     + "Settings > General > iPad Storage. Remove another app: long-press its icon > "
                                     + "Remove App > Delete App, or Settings > General > iPad Storage > app > Delete App.")
                                    .font(.subheadline).foregroundStyle(.white.opacity(0.9))
                                Text("Neko Storage 1.0.1 - dev.dreedxxz.nekostorage")
                                    .font(.caption).foregroundStyle(.white.opacity(0.55))
                            }
                        }
                    }
                    .padding()
                    .frame(maxWidth: 900)
                }
            }
            .navigationTitle("Report")
            .sheet(isPresented: $showShare) {
                ActivityView(items: [reportText])
                    .ignoresSafeArea()
                    .accessibilityIdentifier("report.shareSheet")
            }
        }
    }
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
