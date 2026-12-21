import SwiftUI

enum NekoTheme {
    static let background = LinearGradient(
        colors: [Color(red: 0.05, green: 0.06, blue: 0.12),
                 Color(red: 0.10, green: 0.07, blue: 0.20),
                 Color(red: 0.03, green: 0.10, blue: 0.14)],
        startPoint: .topLeading, endPoint: .bottomTrailing)
    static let accent = Color(red: 0.45, green: 0.85, blue: 1.0)
    static let accent2 = Color(red: 0.75, green: 0.55, blue: 1.0)
    static let danger = Color(red: 1.0, green: 0.30, blue: 0.32)
}

struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
    }
}

struct ScreenBackground: View {
    var body: some View {
        NekoTheme.background.ignoresSafeArea()
    }
}

struct SectionTitle: View {
    var symbol: String
    var title: String
    var subtitle: String = ""
    var identifier: String = ""
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(NekoTheme.accent)
                .frame(width: 34, height: 34)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(.white)
                    .accessibilityIdentifier(identifier)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.caption).foregroundStyle(.white.opacity(0.65))
                }
            }
            Spacer()
        }
    }
}

struct StatRow: View {
    var label: String
    var value: String
    var identifier: String = ""
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.white.opacity(0.75))
            Spacer()
            Text(value).fontWeight(.semibold).foregroundStyle(.white)
                .multilineTextAlignment(.trailing)
                .accessibilityIdentifier(identifier)
        }
        .font(.subheadline)
    }
}

struct StorageBar: View {
    var fraction: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14))
                Capsule()
                    .fill(LinearGradient(colors: [NekoTheme.accent, NekoTheme.accent2],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, geo.size.width * min(1, max(0, fraction))))
            }
        }
        .frame(height: 14)
    }
}

struct PrimaryButton: View {
    var title: String
    var symbol: String
    var isBusy: Bool = false
    var identifier: String = ""
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isBusy { ProgressView().tint(.black) }
                else { Image(systemName: symbol) }
                Text(isBusy ? "Working..." : title).fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(NekoTheme.accent, in: RoundedRectangle(cornerRadius: 14))
            .foregroundStyle(.black)
        }
        .disabled(isBusy)
        .opacity(isBusy ? 0.7 : 1)
        .accessibilityIdentifier(identifier)
    }
}

struct DangerButton: View {
    var title: String
    var symbol: String = "trash.fill"
    var isBusy: Bool = false
    var isEnabled: Bool = true
    var identifier: String = ""
    var action: () -> Void
    var body: some View {
        Button(role: .destructive, action: action) {
            HStack(spacing: 8) {
                if isBusy { ProgressView().tint(.white) }
                else { Image(systemName: symbol) }
                Text(title).fontWeight(.bold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(isEnabled ? NekoTheme.danger : Color.gray.opacity(0.45),
                        in: RoundedRectangle(cornerRadius: 14))
            .foregroundStyle(.white)
        }
        .disabled(isBusy || !isEnabled)
        .accessibilityIdentifier(identifier)
    }
}

struct GhostButton: View {
    var title: String
    var symbol: String
    var isBusy: Bool = false
    var identifier: String = ""
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isBusy { ProgressView().tint(.white) }
                else { Image(systemName: symbol) }
                Text(title).fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
            .foregroundStyle(.white)
        }
        .disabled(isBusy)
        .accessibilityIdentifier(identifier)
    }
}

struct StatusLine: View {
    var text: String
    var body: some View {
        if !text.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "info.circle").foregroundStyle(NekoTheme.accent)
                Text(text).font(.caption).foregroundStyle(.white.opacity(0.85))
                Spacer()
            }
        }
    }
}

/// Result sheet shown after every Force Delete / Force Clear batch.
struct DeleteResultView: View {
    var result: DeleteResult
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 10) {
                                SectionTitle(symbol: result.failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                                             title: result.title)
                                StatRow(label: "Deleted", value: "\(result.deletedCount) items",
                                        identifier: "deleteResult.deleted")
                                StatRow(label: "Space freed", value: Fmt.exactBytes(result.freedBytes),
                                        identifier: "deleteResult.freed")
                                StatRow(label: "Failed", value: "\(result.failures.count) items",
                                        identifier: "deleteResult.failed")
                                if !result.note.isEmpty {
                                    Text(result.note)
                                        .font(.caption).foregroundStyle(.orange)
                                }
                            }
                        }
                        if !result.failures.isEmpty {
                            GlassCard {
                                VStack(alignment: .leading, spacing: 10) {
                                    SectionTitle(symbol: "xmark.octagon", title: "Could not delete")
                                    ForEach(result.failures) { failure in
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(failure.name).font(.subheadline).fontWeight(.semibold)
                                                .foregroundStyle(.white)
                                            Text(failure.reason).font(.caption)
                                                .foregroundStyle(.white.opacity(0.65))
                                        }
                                    }
                                }
                            }
                        }
                        PrimaryButton(title: "Done", symbol: "checkmark", identifier: "deleteResult.done") { dismiss() }
                    }
                    .padding()
                }
            }
            .navigationTitle("Result")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }
}

/// One summary confirmation for a Force Delete batch (no per-file prompts).
struct ForceDeleteConfirmText {
    static func message(count: Int, totalBytes: Int64, locations: String) -> String {
        "Force delete \(count) selected items (\(Fmt.bytes(totalBytes))) from \(locations)?\n\n"
        + "This deletes everything selected in one batch, with no per-file prompts. "
        + "Deleted files cannot be recovered from inside this app."
    }
}
