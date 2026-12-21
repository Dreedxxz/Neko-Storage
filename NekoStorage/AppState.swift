import Foundation
import Photos

struct DeleteFailure: Identifiable, Sendable {
    var id: String { name + reason }
    var name: String
    var reason: String
}

struct DeleteResult: Sendable {
    var deletedCount: Int = 0
    var freedBytes: Int64 = 0
    var failures: [DeleteFailure] = []
    var title: String = "Force Delete Result"
    var note: String = ""
}

@MainActor
final class AppState: ObservableObject {
    @Published var device = DeviceStorage()
    @Published var sandbox: SandboxReport?
    @Published var folder: FolderReport?
    @Published var photos: PhotosReport?

    @Published var isScanningDevice = false
    @Published var isScanningSandbox = false
    @Published var isScanningFolder = false
    @Published var isScanningPhotos = false
    @Published var isDeleting = false
    @Published var deleteProgressText = ""

    @Published var sandboxProgress = ""
    @Published var folderProgress = ""
    @Published var photosProgress = ""
    @Published var sandboxStatus = ""
    @Published var folderStatus = ""
    @Published var photosStatus = ""
    @Published var photosAuthStatus: PHAuthorizationStatus = PhotosEngine.authorizationStatus

    @Published var rememberedFolderName: String?
    private var folderURL: URL?

    let sandboxControl = ScanControl()
    let folderControl = ScanControl()
    let photosControl = ScanControl()

    private let bookmarkKey = "nekoStorage.lastFolderBookmark"

    init() {
        restoreFolderBookmark()
        #if DEBUG
        // UI-test seeding only; compiled out of Release builds.
        if TestSeed.isEnabled {
            TestSeed.seedFiles()
            if CommandLine.arguments.contains("-nekoSeedFolder") {
                folderURL = TestSeed.seededFolderURL
                rememberedFolderName = TestSeed.seededFolderURL.lastPathComponent
            }
        }
        #endif
    }

    // MARK: Device + dashboard

    func refreshDevice() {
        isScanningDevice = true
        device = StorageEngine.deviceStorage()
        isScanningDevice = false
    }

    func refreshAll() async {
        refreshDevice()
        await scanSandbox()
    }

    // MARK: Sandbox

    func scanSandbox() async {
        guard !isScanningSandbox else { return }
        isScanningSandbox = true
        sandboxStatus = ""
        sandboxProgress = "Scanning sandbox..."
        sandboxControl.reset()
        sandboxControl.onProgress = { [weak self] files, bytes in
            Task { @MainActor in
                self?.sandboxProgress = "Scanned \(files) files - \(Fmt.bytes(bytes))"
            }
        }
        let control = sandboxControl
        let report = await Task.detached(priority: .userInitiated) {
            StorageEngine.scanSandbox(control: control)
        }.value
        sandbox = report
        sandboxProgress = ""
        isScanningSandbox = false
        refreshDevice()
    }

    // MARK: Folder

    private func restoreFolderBookmark() {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return }
        var stale = false
        if let url = try? URL(resolvingBookmarkData: data, options: [],
                              relativeTo: nil, bookmarkDataIsStale: &stale) {
            folderURL = url
            rememberedFolderName = url.lastPathComponent
            if stale { saveBookmark(for: url) }
        }
    }

    private func saveBookmark(for url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        if let data = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(data, forKey: bookmarkKey)
        }
    }

    func pickFolder(_ url: URL) async {
        folderURL = url
        rememberedFolderName = url.lastPathComponent
        saveBookmark(for: url)
        await scanFolder()
    }

    func rescanRememberedFolder() async {
        guard folderURL != nil else {
            folderStatus = "No folder remembered yet. Pick a folder first."
            return
        }
        await scanFolder()
    }

    func cancelFolderScan() {
        folderControl.cancel()
        folderProgress = "Cancelling..."
    }

    private func scanFolder() async {
        guard let url = folderURL, !isScanningFolder else { return }
        isScanningFolder = true
        folderStatus = ""
        folderProgress = "Scanning \(url.lastPathComponent)..."
        folderControl.reset()
        folderControl.onProgress = { [weak self] files, bytes in
            Task { @MainActor in
                self?.folderProgress = "Scanned \(files) files - \(Fmt.bytes(bytes))"
            }
        }
        let control = folderControl
        let accessing = url.startAccessingSecurityScopedResource()
        let report = await Task.detached(priority: .userInitiated) {
            StorageEngine.scanFolder(root: url, control: control)
        }.value
        if accessing { url.stopAccessingSecurityScopedResource() }
        folder = report
        folderProgress = ""
        folderStatus = report.cancelled
            ? "Scan cancelled. Results below are partial."
            : "Scan finished: \(report.fileCount) files, \(Fmt.bytes(report.totalBytes))."
        isScanningFolder = false
    }

    func confirmDuplicateGroup(_ group: DuplicateGroup) async -> String {
        guard let url = folderURL else { return "No folder selected." }
        let accessing = url.startAccessingSecurityScopedResource()
        let verdict = await Task.detached(priority: .userInitiated) {
            StorageEngine.confirmDuplicates(group)
        }.value
        if accessing { url.stopAccessingSecurityScopedResource() }
        return verdict
    }

    // MARK: Photos

    func scanPhotos(requestIfNeeded: Bool) async {
        guard !isScanningPhotos else { return }
        photosAuthStatus = PhotosEngine.authorizationStatus
        if photosAuthStatus == .notDetermined && requestIfNeeded {
            photosStatus = "Waiting for Photos permission..."
            photosAuthStatus = await PhotosEngine.requestAuthorization()
        }
        guard photosAuthStatus == .authorized || photosAuthStatus == .limited else {
            photosStatus = ""
            return
        }
        #if DEBUG
        // UI tests: seed Photos deterministically after authorization,
        // before scanning, so seeded items are in this scan's results.
        if TestSeed.isEnabled { await TestSeed.seedPhotosIfRequested() }
        #endif
        isScanningPhotos = true
        photosStatus = ""
        photosProgress = "Scanning photo library (estimated sizes)..."
        photosControl.reset()
        photosControl.onProgress = { [weak self] files, bytes in
            Task { @MainActor in
                self?.photosProgress = "Scanned \(files) items - est. \(Fmt.bytes(bytes))"
            }
        }
        let control = photosControl
        let report = await Task.detached(priority: .userInitiated) {
            PhotosEngine.scan(control: control)
        }.value
        photos = report
        photosProgress = ""
        photosStatus = "Scan finished: \(report.photoCount) photos, \(report.videoCount) videos, est. \(Fmt.bytes(report.estimatedBytes))."
        isScanningPhotos = false
        refreshDevice()
    }

    // MARK: Force Delete - files (sandbox / picked folder)

    /// Batch delete with no per-file prompts. The view shows ONE summary
    /// confirmation before calling this. Bundle files are always refused.
    func forceDeleteFiles(_ files: [ScannedFile], section: String) async -> DeleteResult {
        isDeleting = true
        var result = DeleteResult()
        result.title = "Force Delete Result"
        let deletable = files.filter { $0.deletable }
        for file in files where !file.deletable {
            result.failures.append(DeleteFailure(
                name: file.name,
                reason: "Protected: app bundle / Library files cannot be deleted."))
        }
        let folderAccess = (section == "folder") ? (folderURL?.startAccessingSecurityScopedResource() ?? false) : false
        for (index, file) in deletable.enumerated() {
            deleteProgressText = "Deleting \(index + 1) of \(deletable.count): \(file.name)"
            do {
                try StorageEngine.deleteFile(at: file.path)
                result.deletedCount += 1
                result.freedBytes += file.size
            } catch {
                result.failures.append(DeleteFailure(
                    name: file.name,
                    reason: error.localizedDescription))
            }
        }
        if folderAccess { folderURL?.stopAccessingSecurityScopedResource() }
        deleteProgressText = ""
        isDeleting = false

        // Automatic rescan of the section + dashboard free space.
        if section == "sandbox" { await scanSandbox() }
        if section == "folder" { await scanFolder() }
        refreshDevice()
        return result
    }

    /// Force Clear All: Caches + Temporary contents in one batch.
    func forceClearCachesAndTemp() async -> DeleteResult {
        isDeleting = true
        deleteProgressText = "Force clearing Caches + Temporary..."
        let urls = StorageEngine.sandboxURLs()
        let outcome = await Task.detached(priority: .userInitiated) { () -> DeleteResult in
            var result = DeleteResult()
            result.title = "Force Clear All Result"
            for url in [urls.caches, urls.tmp] {
                let cleared = StorageEngine.clearContents(of: url)
                result.deletedCount += cleared.deletedCount
                result.freedBytes += cleared.freedBytes
                for error in cleared.errors {
                    result.failures.append(DeleteFailure(name: url.lastPathComponent, reason: error))
                }
            }
            return result
        }.value
        deleteProgressText = ""
        isDeleting = false
        await scanSandbox()
        refreshDevice()
        return outcome
    }

    func clearArea(_ areaName: String) async -> DeleteResult {
        isDeleting = true
        deleteProgressText = "Clearing \(areaName)..."
        let urls = StorageEngine.sandboxURLs()
        let target = areaName == "Caches" ? urls.caches : urls.tmp
        let outcome = await Task.detached(priority: .userInitiated) { () -> DeleteResult in
            var result = DeleteResult()
            result.title = "Clear \(areaName) Result"
            let cleared = StorageEngine.clearContents(of: target)
            result.deletedCount = cleared.deletedCount
            result.freedBytes = cleared.freedBytes
            result.failures = cleared.errors.map { DeleteFailure(name: areaName, reason: $0) }
            return result
        }.value
        deleteProgressText = ""
        isDeleting = false
        await scanSandbox()
        refreshDevice()
        return outcome
    }

    // MARK: Force Delete - Photos (system prompt once, iOS requirement)

    func forceDeletePhotos(_ assets: [PhotoAssetInfo]) async -> DeleteResult {
        isDeleting = true
        deleteProgressText = "Deleting \(assets.count) items from Photos..."
        var result = DeleteResult()
        result.title = "Photos Force Delete Result"
        result.note = "Deleted items go to Photos > Albums > Recently Deleted for 30 days. "
            + "Storage is only fully reclaimed after you empty Recently Deleted in the Photos app."
        let identifiers = assets.map { $0.id }
        let fetch = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        var objects: [PHAsset] = []
        fetch.enumerateObjects { asset, _, _ in objects.append(asset) }
        if objects.isEmpty {
            result.failures.append(DeleteFailure(
                name: "Photos", reason: "Selected items were not found in the photo library."))
        } else {
            do {
                // iOS shows ONE system confirmation prompt here. No app can bypass it.
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.deleteAssets(objects as NSArray)
                }
                result.deletedCount = objects.count
                result.freedBytes = assets.reduce(0) { $0 + $1.estimatedBytes }
            } catch {
                result.failures.append(DeleteFailure(
                    name: "Photos",
                    reason: "Delete was cancelled or failed: \(error.localizedDescription)"))
            }
        }
        deleteProgressText = ""
        isDeleting = false
        await scanPhotos(requestIfNeeded: false)
        refreshDevice()
        return result
    }

    // MARK: Report

    func makeReport() -> String {
        var lines: [String] = []
        lines.append("NEKO STORAGE REPORT")
        lines.append("Generated: \(Fmt.date(Date()))")
        lines.append("App: Neko Storage 1.0.1 (dev.dreedxxz.nekostorage)")
        lines.append("")
        lines.append("== DEVICE ==")
        lines.append("Total capacity: \(Fmt.exactBytes(device.totalCapacity))")
        lines.append("Used: \(Fmt.exactBytes(device.used)) (\(Fmt.percent(device.used, of: device.totalCapacity)))")
        lines.append("Free: \(Fmt.exactBytes(device.free))")
        lines.append("Note: iOS does not let any sideloaded app list other apps' sizes.")
        lines.append("Complete per-app list: Settings > General > iPad Storage.")
        lines.append("")
        if let sandbox {
            lines.append("== MY APP SANDBOX (this app only) ==")
            for area in sandbox.areas {
                lines.append("\(area.name): \(Fmt.exactBytes(area.bytes)) - \(area.fileCount) files, \(area.folderCount) folders")
            }
            lines.append("Sandbox total (Documents + Library + tmp): \(Fmt.exactBytes(sandbox.totalBytes))")
            lines.append("Largest files:")
            for file in sandbox.largestFiles.prefix(20) {
                lines.append("- \(Fmt.bytes(file.size))  [\(file.area)] \(file.relativePath)")
            }
            lines.append("")
        } else {
            lines.append("== MY APP SANDBOX ==\nNot scanned yet.\n")
        }
        if let folder {
            lines.append("== PICKED FOLDER: \(folder.folderName) ==")
            lines.append("Total: \(Fmt.exactBytes(folder.totalBytes)) - \(folder.fileCount) files, \(folder.folderCount) folders")
            for category in folder.categories {
                lines.append("\(category.category.rawValue): \(Fmt.bytes(category.bytes)) (\(category.fileCount) files)")
            }
            lines.append("Largest files:")
            for file in folder.largestFiles.prefix(20) {
                lines.append("- \(Fmt.bytes(file.size))  \(file.relativePath)")
            }
            lines.append("Duplicate candidates (same name + size): \(folder.duplicates.count) groups")
            lines.append("")
        } else {
            lines.append("== PICKED FOLDER ==\nNo folder scanned yet.\n")
        }
        if let photos {
            lines.append("== PHOTOS (estimated sizes) ==")
            lines.append("Photos: \(photos.photoCount)  Videos: \(photos.videoCount)")
            lines.append("Estimated total: \(Fmt.exactBytes(photos.estimatedBytes))")
            for year in photos.byYear {
                lines.append("\(year.year): est. \(Fmt.bytes(year.bytes)) (\(year.count) items)")
            }
            lines.append("Largest items:")
            for asset in photos.largest.prefix(20) {
                lines.append("- est. \(Fmt.bytes(asset.estimatedBytes))  \(asset.isVideo ? "Video" : "Photo")  \(Fmt.date(asset.creationDate))  \(asset.pixelWidth)x\(asset.pixelHeight)")
            }
            lines.append("")
        } else {
            lines.append("== PHOTOS ==\nNot scanned yet.\n")
        }
        lines.append("Force Delete limits: Neko Storage can only delete its own sandbox files,")
        lines.append("files in a folder you picked (if writable), and Photos items you select.")
        lines.append("It cannot delete other apps, their data, or system files.")
        return lines.joined(separator: "\n")
    }
}
