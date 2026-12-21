import Foundation

// MARK: - Formatting helpers

enum Fmt {
    static func bytes(_ value: Int64) -> String {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        f.countStyle = .file
        f.includesUnit = true
        f.isAdaptive = true
        return f.string(fromByteCount: value)
    }

    static func exactBytes(_ value: Int64) -> String {
        let n = NumberFormatter()
        n.numberStyle = .decimal
        let grouped = n.string(from: NSNumber(value: value)) ?? "\(value)"
        return "\(bytes(value)) (\(grouped) bytes)"
    }

    static func date(_ date: Date?) -> String {
        guard let date else { return "Unknown" }
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: date)
    }

    static func percent(_ part: Int64, of total: Int64) -> String {
        guard total > 0 else { return "0%" }
        return String(format: "%.1f%%", Double(part) / Double(total) * 100.0)
    }
}

// MARK: - Categories

enum FileCategory: String, CaseIterable, Identifiable, Sendable {
    case video = "Video"
    case audio = "Audio"
    case images = "Images"
    case documents = "Documents"
    case archives = "Archives"
    case apps = "Apps / IPA"
    case other = "Other"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .video: return "film"
        case .audio: return "music.note"
        case .images: return "photo"
        case .documents: return "doc.text"
        case .archives: return "archivebox"
        case .apps: return "app.badge"
        case .other: return "doc"
        }
    }

    static func forExtension(_ ext: String) -> FileCategory {
        switch ext.lowercased() {
        case "mp4", "mov", "m4v", "mkv", "avi", "webm", "3gp", "wmv", "flv", "ts":
            return .video
        case "mp3", "m4a", "aac", "wav", "flac", "ogg", "opus", "aiff", "wma":
            return .audio
        case "jpg", "jpeg", "png", "gif", "heic", "heif", "webp", "bmp", "tiff", "tif", "svg":
            return .images
        case "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "md", "rtf",
             "pages", "numbers", "key", "csv", "epub", "mobi", "log", "json", "xml":
            return .documents
        case "zip", "rar", "7z", "tar", "gz", "bz2", "xz", "zst":
            return .archives
        case "ipa", "apk", "app", "dmg", "pkg", "exe":
            return .apps
        default:
            return .other
        }
    }
}

struct CategoryTotal: Identifiable, Sendable {
    var category: FileCategory
    var bytes: Int64
    var fileCount: Int
    var id: String { category.rawValue }
}

// MARK: - Files

struct ScannedFile: Identifiable, Sendable, Hashable {
    var id: String { path }
    var name: String
    var path: String          // absolute path on disk
    var relativePath: String  // path shown to the user
    var size: Int64
    var modified: Date?
    var ext: String
    var category: FileCategory
    var deletable: Bool
    var area: String          // e.g. "Documents", "Caches", "Folder"
}

struct AreaTotal: Identifiable, Sendable {
    var name: String
    var symbol: String
    var bytes: Int64
    var fileCount: Int
    var folderCount: Int
    var path: String
    var id: String { name }
}

// MARK: - Device

struct DeviceStorage: Sendable {
    var totalCapacity: Int64 = 0
    var availableForImportantUsage: Int64 = 0
    var availableCapacity: Int64 = 0
    var scannedAt: Date?

    var free: Int64 {
        availableForImportantUsage > 0 ? availableForImportantUsage : availableCapacity
    }
    var used: Int64 { max(0, totalCapacity - free) }
    var usedFraction: Double {
        totalCapacity > 0 ? min(1.0, Double(used) / Double(totalCapacity)) : 0
    }
}

// MARK: - Sandbox

struct SandboxReport: Sendable {
    var areas: [AreaTotal] = []
    var categories: [CategoryTotal] = []
    var largestFiles: [ScannedFile] = []
    var totalBytes: Int64 = 0   // Documents + Library + tmp (Caches counted once, inside Library)
    var bundleBytes: Int64 = 0
    var fileCount: Int = 0
    var scannedAt: Date?
    var errors: [String] = []
}

// MARK: - Folder scan

struct DuplicateGroup: Identifiable, Sendable {
    var id: String { "\(size)-\(name.lowercased())" }
    var name: String
    var size: Int64
    var files: [ScannedFile]
    var hashStatus: String = "Not checked"
    var wastedBytes: Int64 { size * Int64(max(0, files.count - 1)) }
}

struct FolderReport: Sendable {
    var folderName: String = ""
    var folderPath: String = ""
    var totalBytes: Int64 = 0
    var fileCount: Int = 0
    var folderCount: Int = 0
    var categories: [CategoryTotal] = []
    var largestFiles: [ScannedFile] = []
    var duplicates: [DuplicateGroup] = []
    var scannedAt: Date?
    var cancelled: Bool = false
    var errors: [String] = []
}

// MARK: - Photos

struct PhotoAssetInfo: Identifiable, Sendable {
    var id: String
    var isVideo: Bool
    var estimatedBytes: Int64
    var creationDate: Date?
    var pixelWidth: Int
    var pixelHeight: Int
    var duration: TimeInterval
    var isFavorite: Bool
    var isScreenshot: Bool
    var isLivePhoto: Bool
}

struct YearTotal: Identifiable, Sendable {
    var year: Int
    var bytes: Int64
    var count: Int
    var id: Int { year }
}

struct PhotosReport: Sendable {
    var photoCount: Int = 0
    var videoCount: Int = 0
    var estimatedBytes: Int64 = 0
    var largest: [PhotoAssetInfo] = []
    var byYear: [YearTotal] = []
    var scannedAt: Date?
    var limitedAccess: Bool = false
}
