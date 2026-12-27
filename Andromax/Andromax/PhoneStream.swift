import AVFoundation
import UniformTypeIdentifiers

/// Plays a video or song straight off the phone. The file is read in fixed-size chunks that are
/// cached and fetched ahead of the playhead, so playback starts at once and keeps going smoothly.
final class PhoneStream: NSObject, AVAssetResourceLoaderDelegate {
    /// What AVFoundation can play; anything else falls back to copying the file first.
    static let playable: Set<String> = ["mp4", "m4v", "mov", "3gp", "m4a", "mp3", "aac", "wav"]
    static let videos: Set<String> = ["mp4", "m4v", "mov", "3gp"]

    static func canStream(_ item: RemoteItem) -> Bool {
        !item.isDirectory && item.size > 0 && playable.contains((item.name as NSString).pathExtension.lowercased())
    }

    static func isVideo(_ item: RemoteItem) -> Bool {
        !item.isDirectory && item.size > 0 && videos.contains((item.name as NSString).pathExtension.lowercased())
    }

    let item: RemoteItem
    private let chunks: Chunks
    private let queue = DispatchQueue(label: "andromax.stream")
    /// Only touched on `queue`.
    private var reads: [ObjectIdentifier: Task<Void, Never>] = [:]

    /// `chunkSize` × `ahead` is how much is kept loaded past the playhead; 4 MB × 16 covers about
    /// 10 s of 4K video. A thumbnail grab uses small chunks and no read-ahead.
    init(item: RemoteItem, backend: FileBackend, chunkSize: Int = 4 << 20, ahead: Int = 16) {
        self.item = item
        chunks = Chunks(size: chunkSize, total: item.size, ahead: ahead) { offset, length in
            try await backend.read(item, offset: offset, length: length)
        }
    }

    func makeAsset() -> AVURLAsset {
        // A made-up scheme, so AVFoundation hands every read to this delegate.
        let ext = (item.name as NSString).pathExtension.lowercased()
        let asset = AVURLAsset(url: URL(string: "andromax-stream://phone/\(UUID().uuidString).\(ext)")!)
        asset.resourceLoader.setDelegate(self, queue: queue)
        return asset
    }

    func stop() {
        queue.async {
            self.reads.values.forEach { $0.cancel() }
            self.reads.removeAll()
        }
        Task { await chunks.drop() }
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest) -> Bool {
        if let info = request.contentInformationRequest {
            let ext = (item.name as NSString).pathExtension
            info.contentType = UTType(filenameExtension: ext)?.identifier ?? UTType.mpeg4Movie.identifier
            info.contentLength = item.size
            info.isByteRangeAccessSupported = true
        }
        guard let wanted = request.dataRequest else {
            request.finishLoading()
            return true
        }
        let start = wanted.requestedOffset
        let end = wanted.requestsAllDataToEndOfResource
            ? item.size
            : min(item.size, wanted.requestedOffset + Int64(wanted.requestedLength))
        let key = ObjectIdentifier(request)
        let chunks = chunks, queue = queue

        reads[key] = Task { [weak self] in
            var offset = start
            var failure: Error?
            while offset < end, !Task.isCancelled {
                do {
                    let piece = try await chunks.bytes(at: offset, upTo: end)
                    if piece.isEmpty || Task.isCancelled { break }
                    queue.async { if !request.isCancelled { wanted.respond(with: piece) } }
                    offset += Int64(piece.count)
                } catch {
                    failure = error
                    break
                }
            }
            let cancelled = Task.isCancelled
            queue.async {
                self?.reads[key] = nil
                guard !cancelled, !request.isCancelled, !request.isFinished else { return }
                if let failure { request.finishLoading(with: failure) } else { request.finishLoading() }
            }
        }
        return true
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, didCancel request: AVAssetResourceLoadingRequest) {
        reads.removeValue(forKey: ObjectIdentifier(request))?.cancel()
    }
}

/// Chunk cache with read-ahead. A chunk being fetched is shared by everyone waiting on it, so
/// AVPlayer's overlapping requests never read the same bytes from the phone twice.
private actor Chunks {
    private let size: Int
    private let total: Int64
    private let ahead: Int
    private let fetch: @Sendable (Int64, Int) async throws -> Data
    private var loaded: [Int: Data] = [:]
    private var recent: [Int] = []
    private var loading: [Int: Task<Data, Error>] = [:]
    /// The chunk playback last asked for; read-ahead always runs from here.
    private var playhead = 0
    /// About 160 MB at most; old chunks are dropped first.
    private let keep = 40
    /// adb copes well with three reads at once; more just contend for the cable.
    private let parallel = 3

    init(size: Int, total: Int64, ahead: Int, fetch: @escaping @Sendable (Int64, Int) async throws -> Data) {
        self.size = size
        self.total = total
        self.ahead = ahead
        self.fetch = fetch
    }

    private var last: Int { Int((total - 1) / Int64(size)) }

    /// The bytes from `offset` to the end of its chunk (or `end`), and keeps the next chunks coming.
    func bytes(at offset: Int64, upTo end: Int64) async throws -> Data {
        let index = Int(offset / Int64(size))
        playhead = index
        // What playback needs now goes first; read-ahead takes the remaining slots.
        if loaded[index] == nil && loading[index] == nil { start(index) }
        readAhead(from: index + 1)
        let chunk = try await self.chunk(index)
        let start = Int(offset - Int64(index) * Int64(size))
        guard start < chunk.count else { return Data() }
        let stop = min(chunk.count, start + Int(end - offset))
        return chunk.subdata(in: start..<stop)
    }

    func drop() {
        loading.values.forEach { $0.cancel() }
        loading.removeAll()
        loaded.removeAll()
        recent.removeAll()
    }

    private func chunk(_ index: Int) async throws -> Data {
        if let data = loaded[index] {
            recent.removeAll { $0 == index }
            recent.append(index)
            return data
        }
        let task = loading[index] ?? start(index)
        return try await task.value
    }

    @discardableResult
    private func start(_ index: Int) -> Task<Data, Error> {
        let offset = Int64(index) * Int64(size)
        let length = Int(min(Int64(size), total - offset))
        let fetch = fetch
        let task = Task { try await fetch(offset, length) }
        loading[index] = task
        Task {
            let data = try? await task.value
            finish(index, data)
        }
        return task
    }

    private func finish(_ index: Int, _ data: Data?) {
        loading[index] = nil
        if let data {
            loaded[index] = data
            recent.append(index)
            while recent.count > keep { loaded[recent.removeFirst()] = nil }
        }
        // Each finished chunk frees a slot: keep filling the buffer ahead of the playhead.
        readAhead(from: playhead + 1)
    }

    private func readAhead(from index: Int) {
        guard ahead > 0, index <= last else { return }
        for next in index...min(index + ahead - 1, last) where loaded[next] == nil && loading[next] == nil {
            guard loading.count < parallel else { return }
            start(next)
        }
    }
}
