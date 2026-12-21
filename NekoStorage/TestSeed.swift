#if DEBUG
import Foundation
import Photos
import UIKit

/// DEBUG-only seeded test data for the full-function UI tests.
/// This entire file is compiled out of Release builds, so the shipped
/// device IPA contains no seed/backdoor code. Activated only by the
/// "-nekoSeedTestData" launch argument (UI tests); never in normal use.
enum TestSeed {

    static var isEnabled: Bool {
        CommandLine.arguments.contains("-nekoSeedTestData")
    }

    static var seededFolderURL: URL {
        StorageEngine.sandboxURLs().documents.appendingPathComponent("NekoTestFolder")
    }

    /// Creates known files in Documents / Caches / tmp and a seeded folder
    /// with duplicates. Idempotent: existing files are overwritten with the
    /// same content so every seeded test launch starts from a known state.
    static func seedFiles() {
        let urls = StorageEngine.sandboxURLs()
        let fm = FileManager.default
        for dir in [urls.documents, urls.caches, urls.tmp, seededFolderURL] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        // Documents (force-delete targets + largest-file rows)
        write(urls.documents.appendingPathComponent("NekoSeed_BigVideo.mp4"), megabytes: 3.0, seed: 0x41)
        write(urls.documents.appendingPathComponent("NekoSeed_Doc.pdf"), megabytes: 1.5, seed: 0x42)
        write(urls.documents.appendingPathComponent("NekoSeed_Notes.txt"), megabytes: 0.2, seed: 0x43)

        // Caches + Temporary (Force Clear targets)
        write(urls.caches.appendingPathComponent("NekoSeed_Cache.bin"), megabytes: 0.8, seed: 0x44)
        write(urls.tmp.appendingPathComponent("NekoSeed_Tmp.bin"), megabytes: 0.6, seed: 0x45)

        // Seeded folder: category mix + identical duplicates + delete target
        let folder = seededFolderURL
        write(folder.appendingPathComponent("seed-movie.mp4"), megabytes: 2.0, seed: 0x51)
        write(folder.appendingPathComponent("seed-photo.jpg"), megabytes: 0.9, seed: 0x52)
        write(folder.appendingPathComponent("seed-archive.zip"), megabytes: 0.7, seed: 0x53)
        write(folder.appendingPathComponent("seed-doc.pdf"), megabytes: 0.5, seed: 0x54)
        write(folder.appendingPathComponent("delete-me.bin"), megabytes: 0.4, seed: 0x55)
        let subA = folder.appendingPathComponent("subA")
        let subB = folder.appendingPathComponent("subB")
        try? fm.createDirectory(at: subA, withIntermediateDirectories: true)
        try? fm.createDirectory(at: subB, withIntermediateDirectories: true)
        // Same name, same size, identical content -> duplicate candidate that
        // SHA-256 verification must confirm as identical.
        write(subA.appendingPathComponent("dup-report.txt"), megabytes: 0.3, seed: 0x56)
        write(subB.appendingPathComponent("dup-report.txt"), megabytes: 0.3, seed: 0x56)
    }

    private static func write(_ url: URL, megabytes: Double, seed: UInt8) {
        let count = Int(megabytes * 1024 * 1024)
        var data = Data(count: count)
        // Deterministic non-zero pattern so identical seeds hash identically.
        data.withUnsafeMutableBytes { buffer in
            guard let base = buffer.baseAddress else { return }
            let bytes = base.assumingMemoryBound(to: UInt8.self)
            for i in 0..<count {
                bytes[i] = seed &+ UInt8(truncatingIfNeeded: i % 251)
            }
        }
        try? data.write(to: url, options: .atomic)
    }

    /// Seeds two generated images into the Photos library (once per install).
    /// Only when "-nekoSeedPhotos" is passed, so the permission prompt only
    /// appears in the Photos test.
    static func seedPhotosIfRequested() {
        guard CommandLine.arguments.contains("-nekoSeedPhotos") else { return }
        let markerKey = "nekoStorage.testSeedPhotosDone"
        guard !UserDefaults.standard.bool(forKey: markerKey) else { return }
        Task {
            let status = await PhotosEngine.requestAuthorization()
            guard status == .authorized || status == .limited else { return }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    for (index, color) in [UIColor.systemCyan, UIColor.systemPurple].enumerated() {
                        let image = makeImage(color: color, label: "NekoSeed \(index + 1)")
                        if let data = image.pngData() {
                            let request = PHAssetCreationRequest.forAsset()
                            request.addResource(with: .photo, data: data, options: nil)
                        }
                    }
                }
                UserDefaults.standard.set(true, forKey: markerKey)
            } catch {
                // Seeding failed; the Photos test will report what it sees.
            }
        }
    }

    private static func makeImage(color: UIColor, label: String) -> UIImage {
        let size = CGSize(width: 1200, height: 900)
        return UIGraphicsImageRenderer(size: size).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 90),
                .foregroundColor: UIColor.white
            ]
            (label as NSString).draw(at: CGPoint(x: 80, y: 380), withAttributes: attributes)
        }
    }
}
#endif
