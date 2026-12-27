import AppKit
import ImageIO
import AVFoundation
import CryptoKit
import UniformTypeIdentifiers

/// Loads tile previews for whatever is on screen. Not observable on purpose: tiles hold it as a
/// plain reference so a thumbnail arriving redraws one tile, not the whole window.
@MainActor
final class Thumbnails {
    private let memory = NSCache<NSString, NSImage>()
    /// Phone read plus decode; at most four tiles in flight keeps the cable and the CPU calm.
    private let gate = Gate(limit: 4)
    weak var backend: FileBackend?

    /// Finished tiles survive restarts, so each file is read from the phone once (see `Cache`).
    private static var folder: URL { Cache.thumbnails }
    /// Tiles saved since the last size check; the cache is trimmed every 100.
    private var saved = 0

    /// Whole photos bigger than this aren't worth reading just for a tile.
    private static let largestPhoto: Int64 = 40_000_000

    init() {
        memory.countLimit = 3000
        Task.detached(priority: .utility) { Cache.trimThumbnails() }
    }

    static func canPreview(_ item: RemoteItem) -> Bool {
        !item.isDirectory && (item.symbol == "photo.fill" || PhoneStream.isVideo(item))
    }

    func cached(_ item: RemoteItem) -> NSImage? { memory.object(forKey: item.id as NSString) }

    func load(_ item: RemoteItem) async -> NSImage? {
        if let hit = cached(item) { return hit }
        guard Self.canPreview(item), let backend else { return nil }
        let file = Self.folder.appendingPathComponent(Self.key(item) + ".jpg")

        // Disk first: no phone round trip at all.
        if let image = await Task.detached(priority: .userInitiated, operation: { Self.decode(try? Data(contentsOf: file)) }).value {
            Task.detached(priority: .utility) { Cache.touch(file) }
            return remember(image, for: item)
        }

        await gate.enter()
        defer { Task { await gate.leave() } }
        // Scrolled past while waiting: don't spend a phone read on it.
        guard !Task.isCancelled else { return nil }

        let frame: CGImage?
        if PhoneStream.isVideo(item) {
            frame = await Self.frame(of: item, backend: backend)
        } else {
            var data = await backend.thumbnailData(item, maxBytes: min(item.size, Self.largestPhoto))
            if data == nil, item.size <= Self.largestPhoto, !Task.isCancelled {
                data = try? await backend.read(item, offset: 0, length: Int(item.size))
            }
            frame = await Task.detached(priority: .userInitiated) { Self.decode(data) }.value
        }
        guard let frame else { return nil }
        saved += 1
        let trim = saved % 100 == 0
        Task.detached(priority: .utility) {
            Self.save(frame, to: file)
            if trim { Cache.trimThumbnails() }
        }
        return remember(frame, for: item)
    }

    func reset() {
        memory.removeAllObjects()
        photos.removeAllObjects()
    }

    private let photos: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 24
        return cache
    }()

    func cachedPhoto(_ item: RemoteItem) -> NSImage? { photos.object(forKey: item.id as NSString) }

    /// A photo at screen size, read straight off the phone (no copy queue, no temp file) and
    /// decoded off the main thread; about a quarter of a second for a 4 MB photo over ADB.
    func photo(_ item: RemoteItem) async -> NSImage? {
        if let hit = cachedPhoto(item) { return hit }
        guard let backend, item.size > 0, item.size <= 80_000_000 else { return nil }
        guard let data = try? await backend.read(item, offset: 0, length: Int(item.size)), !Task.isCancelled else { return nil }
        guard let frame = await Task.detached(priority: .userInitiated, operation: { Self.decode(data, size: 2560) }).value else { return nil }
        let image = NSImage(cgImage: frame, size: NSSize(width: frame.width, height: frame.height))
        photos.setObject(image, forKey: item.id as NSString)
        return image
    }

    private func remember(_ frame: CGImage, for item: RemoteItem) -> NSImage {
        let image = NSImage(cgImage: frame, size: NSSize(width: frame.width, height: frame.height))
        memory.setObject(image, forKey: item.id as NSString)
        return image
    }

    /// Same file, same size, same date: same tile. A changed file gets a new key.
    nonisolated private static func key(_ item: RemoteItem) -> String {
        let text = "\(item.id)|\(item.size)|\(item.modified?.timeIntervalSince1970 ?? 0)"
        return SHA256.hash(data: Data(text.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }

    /// Needs a complete image: decoding a cut-off JPEG fills the missing part with grey.
    /// ImageIO scales JPEGs while decoding, so a 12 MP photo costs about as much as a small one.
    nonisolated private static func decode(_ data: Data?, size: Int = 320) -> CGImage? {
        guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: size,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    nonisolated private static func save(_ image: CGImage, to file: URL) {
        guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        CGImageDestinationFinalize(destination)
    }

    /// A frame half a second in, read through the streamer in 1 MB pieces: usually two reads
    /// (the start and the index at the end of the file), not the whole video.
    nonisolated private static func frame(of item: RemoteItem, backend: FileBackend) async -> CGImage? {
        let stream = PhoneStream(item: item, backend: backend, chunkSize: 1 << 20, ahead: 0)
        defer { stream.stop() }
        let generator = AVAssetImageGenerator(asset: stream.makeAsset())
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 320, height: 320)
        return try? await generator.image(at: CMTime(value: 1, timescale: 2)).image
    }
}

/// At most `limit` tiles in flight; the rest wait their turn (and give up if scrolled away).
private actor Gate {
    private let limit: Int
    private var running = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(limit: Int) { self.limit = limit }

    func enter() async {
        if running < limit {
            running += 1
            return
        }
        await withCheckedContinuation { waiting.append($0) }
    }

    func leave() {
        if waiting.isEmpty {
            running -= 1
        } else {
            waiting.removeFirst().resume()
        }
    }
}
