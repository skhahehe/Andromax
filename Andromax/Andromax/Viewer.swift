import SwiftUI
import Quartz
import AVKit

/// Big look-before-you-copy viewer: photos, videos, audio, PDFs and text, stepped with the arrow keys.
struct Viewer: View {
    @EnvironmentObject private var browser: Browser
    let item: RemoteItem
    @AppStorage(Prefs.autoplay) private var autoplay = true

    private var files: [RemoteItem] { browser.visibleItems.filter { !$0.isDirectory } }
    private var index: Int? { files.firstIndex(of: item) }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture(perform: close)
            VStack(spacing: 0) {
                header
                stage
                facts
            }
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .shadow(color: .black.opacity(0.35), radius: 30, y: 14)
            .padding(28)
        }
        .background(keys)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button(action: close) { Image(systemName: "xmark") }
                .buttonStyle(PassButtonStyle())
                .help("Close (Esc)")
                .accessibilityLabel("Close")
            Button { step(-1) } label: { Image(systemName: "chevron.left") }
                .buttonStyle(PassButtonStyle()).disabled((index ?? 0) == 0)
                .help("Previous (←)").accessibilityLabel("Previous")
            Button { step(1) } label: { Image(systemName: "chevron.right") }
                .buttonStyle(PassButtonStyle()).disabled((index ?? files.count) >= files.count - 1)
                .help("Next (→)").accessibilityLabel("Next")
            Text(item.name).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity)
            Button("Copy to Mac") { browser.download([item], to: Browser.downloadsFolder) }
                .buttonStyle(PassButtonStyle(primary: true))
                .help("Copy to Downloads")
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.divider).frame(height: 1) }
    }

    private var stage: some View {
        MediaStage(item: item, autoplay: autoplay)
    }

    private var facts: some View {
        HStack(spacing: 0) {
            fact("Size", Format.bytes(item.size))
            fact("Modified", item.modifiedText)
            fact("In this folder", index.map { "\($0 + 1) of \(files.count)" } ?? "—")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            FieldLabel(label)
            Text(value).font(.system(size: 13, weight: .semibold)).monospacedDigit().lineLimit(1)
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) { Rectangle().fill(Theme.divider).frame(width: 1) }
    }

    /// Arrow keys and Esc, active only while the viewer is open.
    private var keys: some View {
        ZStack {
            Button("") { step(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { step(1) }.keyboardShortcut(.rightArrow, modifiers: [])
            Button("", action: close).keyboardShortcut(.escape, modifiers: [])
        }
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func step(_ offset: Int) {
        guard let index, files.indices.contains(index + offset) else { return }
        let next = files[index + offset]
        browser.cancelPreviews()
        browser.selection = [next.id]
        browser.viewing = next
    }

    private func close() {
        browser.cancelPreviews()
        browser.viewing = nil
    }
}

/// The media itself, shared by the side preview and the big viewer: streams video and audio,
/// shows photos, PDFs and text through Quick Look once the file is over the cable.
struct MediaStage: View {
    @EnvironmentObject private var browser: Browser
    let item: RemoteItem
    var autoplay: Bool
    @State private var url: URL?
    @State private var failure: String?
    @State private var photo: NSImage?

    private var isPhoto: Bool { item.symbol == "photo.fill" }

    var body: some View {
        ZStack {
            Theme.stage
            if isPhoto {
                // The tile's copy at once, swapped for the full photo a moment later; no spinner.
                if let shown = photo ?? browser.thumbnails.cachedPhoto(item) ?? browser.thumbnails.cached(item) {
                    Image(nsImage: shown).resizable().scaledToFit()
                }
                if let failure {
                    Text(failure).font(.system(size: 12)).foregroundStyle(.white).padding(10).background(Theme.stage.opacity(0.7))
                }
            } else if PhoneStream.canStream(item) {
                StreamPlayer(item: item, autoplay: autoplay).id(item.id)
            } else if let url {
                QuickLookView(url: url, autoplay: autoplay)
            } else {
                // The tile's preview, big, while the real file comes over the cable.
                if let thumb = browser.thumbnails.cached(item) {
                    Image(nsImage: thumb).resizable().scaledToFit().opacity(0.9)
                }
                VStack(spacing: 10) {
                    if let failure {
                        Text(failure).font(.system(size: 13)).foregroundStyle(.white).multilineTextAlignment(.center)
                        Button("Try Again") { Task { await load() } }.buttonStyle(PassButtonStyle())
                    } else if browser.thumbnails.cached(item) == nil || item.size > 20_000_000 {
                        let live = browser.activity?.name == item.name ? browser.activity : nil
                        Text("LOADING \(Format.bytes(item.size))").font(Theme.display(16)).tracking(0.9).foregroundStyle(.white)
                        InkBar(fraction: live?.fraction, height: 4, track: .white.opacity(0.25), fill: .white)
                            .frame(maxWidth: 220)
                    }
                }
                .padding(14)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .task(id: item.id) { await load() }
    }

    private func load() async {
        url = nil
        failure = nil
        photo = nil
        if isPhoto {
            photo = await browser.thumbnails.photo(item)
            if photo == nil, !Task.isCancelled { failure = "Couldn't load the full photo." }
            return
        }
        guard !PhoneStream.canStream(item) else { return }
        // Clicking through files quickly shouldn't queue a download for each one.
        try? await Task.sleep(nanoseconds: 150_000_000)
        guard !Task.isCancelled else { return }
        browser.cancelPreviews()
        do {
            let fetched = try await browser.previewFile(item)
            guard !Task.isCancelled else { return }
            url = fetched
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}

/// Plays straight off the phone; starts in about a second, whatever the file size.
private struct StreamPlayer: View {
    @EnvironmentObject private var browser: Browser
    let item: RemoteItem
    let autoplay: Bool
    @State private var stream: PhoneStream?
    @State private var player: AVPlayer?

    var body: some View {
        PlayerView(player: player)
            .onAppear {
                guard player == nil, let made = browser.stream(item) else { return }
                stream = made
                let player = AVPlayer(playerItem: AVPlayerItem(asset: made.makeAsset()))
                self.player = player
                if autoplay { player.play() }
            }
            .onDisappear {
                player?.pause()
                player?.replaceCurrentItem(with: nil)
                stream?.stop()
            }
    }
}

/// AVKit's native Mac player (SwiftUI's VideoPlayer crashes loading its AVKit overlay on macOS).
private struct PlayerView: NSViewRepresentable {
    let player: AVPlayer?

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .floating
        view.showsFullScreenToggleButton = true
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}

/// Quick Look's own previewer: plays video and audio, pages PDFs, shows images at full size.
private struct QuickLookView: NSViewRepresentable {
    let url: URL
    let autoplay: Bool

    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal)!
        view.autostarts = autoplay
        view.previewItem = url as NSURL
        return view
    }

    func updateNSView(_ view: QLPreviewView, context: Context) {
        if (view.previewItem as? NSURL) as URL? != url { view.previewItem = url as NSURL }
    }

    static func dismantleNSView(_ view: QLPreviewView, coordinator: ()) {
        view.close()
    }
}
