import SwiftUI

/// Andromax → Settings…: what the app keeps on disk, live, and a way to clear it.
struct SettingsView: View {
    @EnvironmentObject private var browser: Browser
    @State private var thumbnails: Int64 = 0
    @State private var temporary: Int64 = 0
    @State private var clearing = false

    var body: some View {
        Form {
            Section {
                LabeledContent("Thumbnails") {
                    Text("\(Format.bytes(thumbnails)) of \(Format.bytes(Cache.thumbnailLimit))").monospacedDigit()
                }
                ProgressView(value: min(Double(thumbnails) / Double(Cache.thumbnailLimit), 1))
                    .accessibilityLabel("Thumbnail cache used")
                LabeledContent("Temporary files") {
                    Text(Format.bytes(temporary)).monospacedDigit()
                }
                HStack {
                    Text("Thumbnails are kept so photos show instantly next time. At 1 GB the ones you looked at longest ago are removed first. Temporary files are deleted when the phone disconnects or Andromax quits.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 12)
                    Button(clearing ? "Clearing…" : "Clear Cache", action: clear)
                        .disabled(clearing || thumbnails + temporary == 0)
                }
            } header: {
                Text("Cache")
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize()
        .task {
            // Live while the window is open: thumbnails arrive as you browse.
            while !Task.isCancelled {
                await measure()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private func measure() async {
        let sizes = await Task.detached(priority: .utility) {
            (Cache.size(of: Cache.thumbnails), Cache.size(of: Cache.temporary))
        }.value
        thumbnails = sizes.0
        temporary = sizes.1
    }

    private func clear() {
        clearing = true
        browser.thumbnails.reset()
        Task {
            await Task.detached(priority: .userInitiated) {
                Cache.clearThumbnails()
                Cache.clearTemporary()
            }.value
            await measure()
            clearing = false
        }
    }
}
