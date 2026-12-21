import Foundation
import CryptoKit

/// Thread-safe cancellation + progress control for long scans.
final class ScanControl: @unchecked Sendable {
    private let lock = NSLock()
    private var _cancelled = false
    var onProgress: (@Sendable (Int, Int64) -> Void)?

    var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return _cancelled
    }
    func cancel() {
        lock.lock(); _cancelled = true; lock.unlock()
    }
    func reset() {
        lock.lock(); _cancelled = false; lock.unlock()
    }
    func report(files: Int, bytes: Int64) {
        onProgress?(files, bytes)
    }
}

enum StorageEngine {

    // MARK: Device capacity

    static func deviceStorage() -> DeviceStorage {
        var result = DeviceStorage()
        result.scannedAt = Date()
        let home = URL(fileURLWithPath: NSHomeDirectory())
        if let values = try? home.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ]) {
            result.totalCapacity = Int64(values.volumeTotalCapacity ?? 0)
            result.availableForImportantUsage = values.volumeAvailableCapacityForImportantUsage ?? 0
            result.availableCapacity = Int64(values.volumeAvailableCapacity ?? 0)
        }
        return result
    }

    // MARK: Generic recursive scan

    struct RawScan {
        var totalBytes: Int64 = 0
        var fileCount: Int = 0
        var folderCount: Int = 0
        var files: [ScannedFile] = []
        var errors: [String] = []
        var cancelled: Bool = false
    }

    /// Recursively scans `root`. `keepAllFiles` keeps every file (folder scan,
    /// needed for duplicates); otherwise only files are collected and the
    /// caller trims to the largest ones.
    static func scan(root: URL,
                     area: String,
                     deletableRoot: Bool,
                     control: ScanControl? = nil,
                     progressBase: (files: Int, bytes: Int64) = (0, 0)) -> RawScan {
        var result = RawScan()
        let fm = FileManager.default
        let keys: [URLResourceKey] = [
            .isRegularFileKey, .isDirectoryKey, .fileSizeKey,
            .totalFileAllocatedSizeKey, .contentModificationDateKey
        ]
        guard fm.fileExists(atPath: root.path) else {
            result.errors.append("\(area): folder does not exist yet.")
            return result
        }
        guard let enumerator = fm.enumerator(
            at: root,
            includingPropertiesForKeys: keys,
            options: [.skipsPackageDescendants],
            errorHandler: { url, error in
                result.errors.append("\(url.lastPathComponent): \(error.localizedDescription)")
                return true
            }) else {
            result.errors.append("\(area): could not open folder.")
            return result
        }

        let rootPath = root.standardizedFileURL.path
        var sinceReport = 0
        for case let url as URL in enumerator {
            if let control, control.isCancelled {
                result.cancelled = true
                break
            }
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            if values.isDirectory == true {
                result.folderCount += 1
                continue
            }
            guard values.isRegularFile == true else { continue }
            let size = Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
            let fullPath = url.standardizedFileURL.path
            var relative = fullPath
            if fullPath.hasPrefix(rootPath) {
                relative = String(fullPath.dropFirst(rootPath.count))
                if relative.hasPrefix("/") { relative.removeFirst() }
            }
            let ext = url.pathExtension.lowercased()
            result.files.append(ScannedFile(
                name: url.lastPathComponent,
                path: fullPath,
                relativePath: relative.isEmpty ? url.lastPathComponent : relative,
                size: size,
                modified: values.contentModificationDate,
                ext: ext,
                category: FileCategory.forExtension(ext),
                deletable: deletableRoot,
                area: area
            ))
            result.totalBytes += size
            result.fileCount += 1
            sinceReport += 1
            if sinceReport >= 200 {
                sinceReport = 0
                control?.report(files: progressBase.files + result.fileCount,
                                bytes: progressBase.bytes + result.totalBytes)
            }
        }
        control?.report(files: progressBase.files + result.fileCount,
                        bytes: progressBase.bytes + result.totalBytes)
        return result
    }

    static func categoryTotals(from files: [ScannedFile]) -> [CategoryTotal] {
        var map: [FileCategory: CategoryTotal] = [:]
        for file in files {
            var entry = map[file.category] ?? CategoryTotal(category: file.category, bytes: 0, fileCount: 0)
            entry.bytes += file.size
            entry.fileCount += 1
            map[file.category] = entry
        }
        return map.values.sorted { $0.bytes > $1.bytes }
    }

    // MARK: Sandbox scan

    static func sandboxURLs() -> (documents: URL, library: URL, caches: URL, tmp: URL, bundle: URL) {
        let fm = FileManager.default
        let documents = fm.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Documents")
        let library = fm.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library")
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? library.appendingPathComponent("Caches")
        return (documents, library, caches, fm.temporaryDirectory, Bundle.main.bundleURL)
    }

    static func scanSandbox(control: ScanControl) -> SandboxReport {
        let urls = sandboxURLs()
        var report = SandboxReport()
        report.scannedAt = Date()

        let docs = scan(root: urls.documents, area: "Documents", deletableRoot: true, control: control)
        let lib = scan(root: urls.library, area: "Library", deletableRoot: false, control: control,
                       progressBase: (docs.fileCount, docs.totalBytes))
        // Caches is inside Library: scan separately for its own card, and mark
        // cache files deletable in the largest-files list.
        let caches = scan(root: urls.caches, area: "Caches", deletableRoot: true, control: control)
        let tmp = scan(root: urls.tmp, area: "Temporary", deletableRoot: true, control: control,
                       progressBase: (docs.fileCount + lib.fileCount, docs.totalBytes + lib.totalBytes))
        let bundle = scan(root: urls.bundle, area: "App Bundle", deletableRoot: false, control: control)

        report.areas = [
            AreaTotal(name: "Documents", symbol: "folder", bytes: docs.totalBytes,
                      fileCount: docs.fileCount, folderCount: docs.folderCount, path: urls.documents.path),
            AreaTotal(name: "Library", symbol: "books.vertical", bytes: lib.totalBytes,
                      fileCount: lib.fileCount, folderCount: lib.folderCount, path: urls.library.path),
            AreaTotal(name: "Library / Caches", symbol: "tray.full", bytes: caches.totalBytes,
                      fileCount: caches.fileCount, folderCount: caches.folderCount, path: urls.caches.path),
            AreaTotal(name: "Temporary (tmp)", symbol: "clock.arrow.circlepath", bytes: tmp.totalBytes,
                      fileCount: tmp.fileCount, folderCount: tmp.folderCount, path: urls.tmp.path),
            AreaTotal(name: "App Bundle (read-only)", symbol: "app", bytes: bundle.totalBytes,
                      fileCount: bundle.fileCount, folderCount: bundle.folderCount, path: urls.bundle.path)
        ]
        // Caches already counted inside Library, so do not add it twice.
        report.totalBytes = docs.totalBytes + lib.totalBytes + tmp.totalBytes
        report.bundleBytes = bundle.totalBytes
        report.fileCount = docs.fileCount + lib.fileCount + tmp.fileCount

        // Largest files: Documents + Library + tmp + bundle. Files under
        // Caches get deletable = true even though they came from Library scan.
        let cachesPath = urls.caches.standardizedFileURL.path
        var all = docs.files + tmp.files + bundle.files
        for var file in lib.files {
            if file.path.hasPrefix(cachesPath) {
                file.deletable = true
                file.area = "Caches"
            }
            all.append(file)
        }
        report.largestFiles = Array(all.sorted { $0.size > $1.size }.prefix(100))
        report.categories = categoryTotals(from: docs.files + lib.files + tmp.files)
        report.errors = docs.errors + lib.errors + tmp.errors + bundle.errors
        return report
    }

    // MARK: Folder scan

    static func scanFolder(root: URL, control: ScanControl) -> FolderReport {
        var report = FolderReport()
        report.folderName = root.lastPathComponent
        report.folderPath = root.path
        report.scannedAt = Date()

        let raw = scan(root: root, area: "Picked Folder", deletableRoot: true, control: control)
        report.totalBytes = raw.totalBytes
        report.fileCount = raw.fileCount
        report.folderCount = raw.folderCount
        report.cancelled = raw.cancelled
        report.errors = raw.errors
        report.categories = categoryTotals(from: raw.files)
        report.largestFiles = Array(raw.files.sorted { $0.size > $1.size }.prefix(100))

        // Duplicate candidates: same size AND same file name. Candidates only,
        // not proven duplicates until the optional SHA-256 check matches.
        var groups: [String: [ScannedFile]] = [:]
        for file in raw.files where file.size > 0 {
            groups["\(file.size)|\(file.name.lowercased())", default: []].append(file)
        }
        report.duplicates = groups.values
            .filter { $0.count > 1 }
            .map { files in
                DuplicateGroup(name: files[0].name, size: files[0].size,
                               files: files.sorted { $0.relativePath < $1.relativePath })
            }
            .sorted { $0.wastedBytes > $1.wastedBytes }
        return report
    }

    // MARK: SHA-256 duplicate confirmation (size-capped)

    static let hashSizeCap: Int64 = 256 * 1024 * 1024  // 256 MB per file

    static func sha256(ofFileAt path: String) -> String? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = handle.readData(ofLength: 1_048_576)
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Returns a human-readable verdict for one duplicate-candidate group.
    static func confirmDuplicates(_ group: DuplicateGroup) -> String {
        if group.size > hashSizeCap {
            return "Too large to hash in app (cap \(Fmt.bytes(hashSizeCap)) per file). Still only candidates."
        }
        if group.files.count > 20 {
            return "Too many files in this group to hash in app. Still only candidates."
        }
        var hashes: [String] = []
        for file in group.files {
            guard let hash = sha256(ofFileAt: file.path) else {
                return "Could not read \(file.name) for hashing."
            }
            hashes.append(hash)
        }
        if Set(hashes).count == 1 {
            return "Confirmed identical by SHA-256 (\(hashes[0].prefix(16))...)."
        }
        return "Not identical: SHA-256 hashes differ."
    }

    // MARK: Deletion (own sandbox / picked folder only)

    /// Deletes one file. Sandbox callers must pass a path already validated
    /// as deletable; this function re-checks the bundle is never touched.
    static func deleteFile(at path: String) throws {
        let bundlePath = Bundle.main.bundleURL.standardizedFileURL.path
        guard !path.hasPrefix(bundlePath) else {
            throw NSError(domain: "NekoStorage", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "App bundle files cannot be deleted."])
        }
        try FileManager.default.removeItem(atPath: path)
    }

    /// Deletes the contents (not the folder itself) of Caches or tmp.
    static func clearContents(of url: URL) -> (freedBytes: Int64, deletedCount: Int, errors: [String]) {
        let fm = FileManager.default
        var freed: Int64 = 0
        var deleted = 0
        var errors: [String] = []
        let before = scan(root: url, area: url.lastPathComponent, deletableRoot: true)
        freed = before.totalBytes
        guard let children = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else {
            return (0, 0, ["Could not list \(url.lastPathComponent)."])
        }
        for child in children {
            do {
                try fm.removeItem(at: child)
                deleted += 1
            } catch {
                errors.append("\(child.lastPathComponent): \(error.localizedDescription)")
            }
        }
        if !errors.isEmpty {
            let after = scan(root: url, area: url.lastPathComponent, deletableRoot: true)
            freed = max(0, before.totalBytes - after.totalBytes)
        }
        return (freed, deleted, errors)
    }
}
