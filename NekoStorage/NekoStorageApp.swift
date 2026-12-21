import SwiftUI

@main
struct NekoStorageApp: App {
    @StateObject private var state = AppState()
    // CI screenshot support: launch with "-nekoTab sandbox|folder|photos|report"
    // to open on that tab. No effect in normal use.
    @State private var selection: Int = {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "-nekoTab"), index + 1 < args.count {
            switch args[index + 1] {
            case "sandbox": return 1
            case "folder": return 2
            case "photos": return 3
            case "report": return 4
            default: return 0
            }
        }
        return 0
    }()

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selection) {
                DashboardView()
                    .tabItem { Label("Dashboard", systemImage: "internaldrive") }
                    .tag(0)
                SandboxView()
                    .tabItem { Label("Sandbox", systemImage: "shippingbox.fill") }
                    .tag(1)
                FolderView()
                    .tabItem { Label("Folder", systemImage: "folder.fill") }
                    .tag(2)
                PhotosView()
                    .tabItem { Label("Photos", systemImage: "photo.on.rectangle.angled") }
                    .tag(3)
                ReportView()
                    .tabItem { Label("Report", systemImage: "doc.text.fill") }
                    .tag(4)
            }
            .environmentObject(state)
            .tint(NekoTheme.accent)
            .preferredColorScheme(.dark)
        }
    }
}
