import Foundation
import Photos

enum PhotosEngine {

    static var authorizationStatus: PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    static func requestAuthorization() async -> PHAuthorizationStatus {
        await withCheckedContinuation { continuation in
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                continuation.resume(returning: status)
            }
        }
    }

    /// Estimated size of one asset: sum of its PHAssetResource file sizes.
    /// `fileSize` is not a public property, so it is read defensively via KVC
    /// and the total is always labeled "estimated" in the UI.
    static func estimatedBytes(for asset: PHAsset) -> Int64 {
        var total: Int64 = 0
        for resource in PHAssetResource.assetResources(for: asset) {
            if let size = resource.value(forKey: "fileSize") as? NSNumber {
                total += size.int64Value
            }
        }
        return total
    }

    /// Runs off the main thread. Read-only: this app never deletes photos.
    static func scan(control: ScanControl) -> PhotosReport {
        var report = PhotosReport()
        report.scannedAt = Date()
        report.limitedAccess = authorizationStatus == .limited

        let options = PHFetchOptions()
        options.includeHiddenAssets = false
        let assets = PHAsset.fetchAssets(with: options)
        var all: [PhotoAssetInfo] = []
        all.reserveCapacity(assets.count)
        var yearMap: [Int: YearTotal] = [:]
        let calendar = Calendar.current
        var processed = 0

        assets.enumerateObjects { asset, _, stop in
            if control.isCancelled {
                stop.pointee = true
                return
            }
            let bytes = estimatedBytes(for: asset)
            let isVideo = asset.mediaType == .video
            if isVideo { report.videoCount += 1 } else { report.photoCount += 1 }
            report.estimatedBytes += bytes

            let info = PhotoAssetInfo(
                id: asset.localIdentifier,
                isVideo: isVideo,
                estimatedBytes: bytes,
                creationDate: asset.creationDate,
                pixelWidth: asset.pixelWidth,
                pixelHeight: asset.pixelHeight,
                duration: asset.duration,
                isFavorite: asset.isFavorite,
                isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot),
                isLivePhoto: asset.mediaSubtypes.contains(.photoLive)
            )
            all.append(info)

            if let date = asset.creationDate {
                let year = calendar.component(.year, from: date)
                var entry = yearMap[year] ?? YearTotal(year: year, bytes: 0, count: 0)
                entry.bytes += bytes
                entry.count += 1
                yearMap[year] = entry
            }

            processed += 1
            if processed % 200 == 0 {
                control.report(files: processed, bytes: report.estimatedBytes)
            }
        }
        control.report(files: processed, bytes: report.estimatedBytes)
        report.largest = Array(all.sorted { $0.estimatedBytes > $1.estimatedBytes }.prefix(50))
        report.byYear = yearMap.values.sorted { $0.year > $1.year }
        return report
    }
}
