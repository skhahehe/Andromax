import Foundation

/// Andromax's files on disk: thumbnails (kept, capped at 1 GB) and temporary full files for
/// previews and drags to Finder (removed on disconnect, on quit and at the next launch).
enum Cache {
    static let thumbnailLimit: Int64 = 1_000_000_000
    /// Trimming goes a little below the limit so it doesn't run again after every new tile.
    static let trimTarget: Int64 = 900_000_000

    static let thumbnails: URL = folder(FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Andromax/Thumbnails", isDirectory: true))
    static let temporary: URL = folder(FileManager.default.temporaryDirectory
        .appendingPathComponent("Andromax", isDirectory: true))

    private static func folder(_ url: URL) -> URL {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A fresh folder for one temporary file.
    static func newTemporaryFolder() throws -> URL {
        let url = temporary.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func size(of folder: URL) -> Int64 {
        files(in: folder).reduce(0) { $0 + $1.size }
    }

    /// Over the limit: delete the tiles looked at longest ago until it's back under the target.
    static func trimThumbnails(in folder: URL = thumbnails, limit: Int64 = thumbnailLimit, target: Int64 = trimTarget) {
        let all = files(in: folder)
        var total = all.reduce(0) { $0 + $1.size }
        guard total > limit else { return }
        for file in all.sorted(by: { $0.used < $1.used }) {
            guard total > target else { break }
            if (try? FileManager.default.removeItem(at: file.url)) != nil { total -= file.size }
        }
    }

    /// Marks a tile as just used, so trimming keeps it.
    static func touch(_ file: URL) {
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
    }

    static func clearTemporary() {
        let items = (try? FileManager.default.contentsOfDirectory(at: temporary, includingPropertiesForKeys: nil)) ?? []
        items.forEach { try? FileManager.default.removeItem(at: $0) }
    }

    static func clearThumbnails() {
        let items = (try? FileManager.default.contentsOfDirectory(at: thumbnails, includingPropertiesForKeys: nil)) ?? []
        items.forEach { try? FileManager.default.removeItem(at: $0) }
    }

    private static func files(in folder: URL) -> [(url: URL, size: Int64, used: Date)] {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .contentModificationDateKey, .isRegularFileKey]
        guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys) else { return [] }
        var result: [(URL, Int64, Date)] = []
        for case let url as URL in walker {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            result.append((url, Int64(values.totalFileAllocatedSize ?? 0), values.contentModificationDate ?? .distantPast))
        }
        return result
    }
}
