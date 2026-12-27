import AppKit
import ImageIO
import UniformTypeIdentifiers

/// A made-up phone with generated photos, for screenshots and for trying the app without a phone.
/// Start Andromax with `-demo YES` to use it. Nothing here touches a real device or real files.
final class DemoBackend: FileBackend {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "demo") }
    static let device = PhoneDevice(id: "demo", name: "Pixel 8", adbSerial: "demo", adbState: "device", mtp: nil)

    let transport = Transport.adb
    private var tree: [String: [RemoteItem]] = [:]
    private let lock = NSLock()

    init() {
        let now = Date()
        func folder(_ path: String) -> RemoteItem {
            RemoteItem(id: path, name: (path as NSString).lastPathComponent, isDirectory: true, size: 0, modified: now, path: path)
        }
        func file(_ dir: String, _ name: String, _ size: Int64, _ date: Date) -> RemoteItem {
            RemoteItem(id: "\(dir)/\(name)", name: name, isDirectory: false, size: size, modified: date, path: "\(dir)/\(name)")
        }
        var random = SplitMix(seed: 7)
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyyMMdd_HHmmss"

        tree["/demo"] = ["Android", "DCIM", "Documents", "Download", "Movies", "Music", "Pictures"].map { folder("/demo/\($0)") }
        tree["/demo/DCIM"] = [folder("/demo/DCIM/Camera")]
        tree["/demo/Pictures"] = [folder("/demo/Pictures/Screenshots")]
        for empty in ["Android", "Documents", "Movies", "Music"] { tree["/demo/\(empty)"] = [] }

        // 12 photos newer than the last connection (two days ago), so the NEW strip shows.
        var camera: [RemoteItem] = []
        var when = now.addingTimeInterval(-3_600)
        for index in 0..<64 {
            let name = "PXL_\(stamp.string(from: when))\(String(format: "%03d", random.next(1000))).jpg"
            camera.append(file("/demo/DCIM/Camera", name, Int64(2_100_000 + random.next(3_700_000)), when))
            when.addTimeInterval(-(index < 11 ? Double(1_200 + random.next(9_000)) : Double(40_000 + random.next(150_000))))
        }
        tree["/demo/DCIM/Camera"] = camera

        var shots: [RemoteItem] = []
        when = now.addingTimeInterval(-7_200)
        for _ in 0..<18 {
            shots.append(file("/demo/Pictures/Screenshots", "Screenshot_\(stamp.string(from: when)).png", Int64(300_000 + random.next(1_300_000)), when))
            when.addTimeInterval(-Double(20_000 + random.next(160_000)))
        }
        tree["/demo/Pictures/Screenshots"] = shots

        when = now.addingTimeInterval(-20_000)
        tree["/demo/Download"] = [("boarding-pass-PK301.pdf", 210_000), ("invoice-december.pdf", 480_000), ("lecture-notes-week12.pdf", 6_300_000),
                                  ("wallpaper-dunes.jpg", 3_900_000), ("podcast-ep42.mp3", 58_700_000), ("offline-map.zip", 212_500_000)].map { entry in
            when.addTimeInterval(-Double(30_000 + random.next(200_000)))
            return file("/demo/Download", entry.0, Int64(entry.1), when)
        }
        // Last connection two days ago, so the newest photos carry NEW tags.
        UserDefaults.standard.set(now.addingTimeInterval(-2 * 86_400), forKey: "lastConnected.demo")
    }

    func status() async -> PhoneStatus {
        PhoneStatus(batteryPercent: 76, charging: true, freeBytes: 41_200_000_000, totalBytes: 128_000_000_000)
    }

    func thumbnailData(_ item: RemoteItem, maxBytes: Int64) async -> Data? { Self.picture(for: item, width: 320) }

    func read(_ item: RemoteItem, offset: Int64, length: Int) async throws -> Data {
        guard let data = Self.picture(for: item, width: 1600) else { return Data() }
        let start = min(Int(offset), data.count)
        return data.subdata(in: start..<min(start + length, data.count))
    }

    func roots() async throws -> [RemoteItem] {
        [RemoteItem(id: "/demo", name: "Internal Storage", isDirectory: true, size: 0, modified: nil, path: "/demo")]
    }

    func list(_ directory: RemoteItem) async throws -> [RemoteItem] {
        try await Task.sleep(nanoseconds: 120_000_000)
        return lock.withLock { tree[directory.path] ?? [] }
    }

    func makeDirectory(named name: String, in directory: RemoteItem) async throws {
        let path = "\(directory.path)/\(name)"
        lock.withLock {
            tree[directory.path, default: []].append(RemoteItem(id: path, name: name, isDirectory: true, size: 0, modified: Date(), path: path))
            tree[path] = []
        }
    }

    func rename(_ item: RemoteItem, to newName: String) async throws {
        throw TransferError("Renaming isn't available in demo mode.")
    }

    func delete(_ item: RemoteItem) async throws {
        let parent = (item.path as NSString).deletingLastPathComponent
        lock.withLock { tree[parent]?.removeAll { $0.id == item.id } }
    }

    func download(_ item: RemoteItem, to localURL: URL, control: TransferControl) async throws {
        try await pretendCopy(bytes: item.size, speed: 36_800_000, control: control)
        try (Self.picture(for: item, width: 1600) ?? Data()).write(to: localURL)
    }

    func upload(_ localURL: URL, into directory: RemoteItem, existing: RemoteItem?, control: TransferControl) async throws {
        let size = Browser.localSize(of: localURL)
        try await pretendCopy(bytes: size, speed: 31_400_000, control: control)
        let path = "\(directory.path)/\(localURL.lastPathComponent)"
        lock.withLock {
            tree[directory.path, default: []].removeAll { $0.id == path }
            tree[directory.path, default: []].insert(RemoteItem(id: path, name: localURL.lastPathComponent, isDirectory: false, size: size, modified: Date(), path: path), at: 0)
        }
    }

    func close() {}

    /// Copies take as long as they would over a cable at `speed` bytes a second.
    private func pretendCopy(bytes: Int64, speed: Double, control: TransferControl) async throws {
        let seconds = max(Double(bytes) / speed, 0.4)
        let steps = Int(seconds * 20)
        for step in 1...steps {
            if control.isCancelled { throw CancellationError() }
            try await Task.sleep(nanoseconds: 50_000_000)
            control.report(Double(step) / Double(steps), nil)
        }
    }

    /// A generated landscape: sky, sun and two hill ridges, different for every file name.
    static func picture(for item: RemoteItem, width: Int) -> Data? {
        let ext = (item.name as NSString).pathExtension.lowercased()
        guard ["jpg", "jpeg", "png"].contains(ext) else { return nil }
        var random = SplitMix(seed: item.name.utf8.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1)) &* 1099511628211 })
        let portrait = ext == "png"
        let size = portrait ? CGSize(width: width * 9 / 20, height: width) : CGSize(width: width, height: width * 3 / 4)
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let skies: [(UInt32, UInt32)] = [(0x2E5C8A, 0xA9C8E0), (0x6A4C7A, 0xF2B28A), (0x1F3B4D, 0x7FA7B5), (0x8C4A3B, 0xF4D29C), (0x35506B, 0xD9E4EC)]
        let sky = skies[random.next(skies.count)]
        let gradient = CGGradient(colorsSpace: nil, colors: [cg(sky.0), cg(sky.1)] as CFArray, locations: [0, 1])!
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size.height), end: .zero, options: [])
        context.setFillColor(CGColor(red: 1, green: 1, blue: 0.95, alpha: 0.75))
        let sun = size.width * 0.07
        context.fillEllipse(in: CGRect(x: size.width * (0.2 + Double(random.next(60)) / 100), y: size.height * 0.62, width: sun, height: sun))
        for (index, shade) in [0x3D4F45, 0x23302A].enumerated() {
            let base = size.height * (0.42 - Double(index) * 0.16)
            context.setFillColor(cg(UInt32(shade)))
            context.move(to: .zero)
            context.addLine(to: CGPoint(x: 0, y: base))
            var x = 0.0
            while x < size.width {
                let next = x + size.width / 4
                context.addQuadCurve(to: CGPoint(x: next, y: base + Double(random.next(Int(size.height / 5))) - size.height / 10),
                                     control: CGPoint(x: x + size.width / 8, y: base + Double(random.next(Int(size.height / 4)))))
                x = next
            }
            context.addLine(to: CGPoint(x: size.width, y: 0))
            context.closePath()
            context.fillPath()
        }
        guard let image = context.makeImage() else { return nil }
        let data = NSMutableData()
        let type = (portrait ? UTType.png : UTType.jpeg).identifier as CFString
        guard let destination = CGImageDestinationCreateWithData(data, type, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    private static func cg(_ hex: UInt32) -> CGColor {
        CGColor(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, alpha: 1)
    }
}

/// Small deterministic generator so the demo looks the same on every launch.
private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next(_ bound: Int) -> Int {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return Int((z ^ (z >> 31)) % UInt64(max(bound, 1)))
    }
}
