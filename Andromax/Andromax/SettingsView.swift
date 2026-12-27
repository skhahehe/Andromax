import SwiftUI

/// Andromax → Settings… (⌘,)
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }
            CopySettings().tabItem { Label("Copies & Viewer", systemImage: "arrow.down.doc") }
            CacheSettings().tabItem { Label("Cache", systemImage: "internaldrive") }
            AboutSettings().tabItem { Label("About", systemImage: "person.crop.circle") }
        }
        .frame(width: 520)
    }
}

private struct GeneralSettings: View {
    @EnvironmentObject private var browser: Browser
    @AppStorage(Prefs.appearance) private var appearance = "system"
    @AppStorage(Prefs.tileSize) private var tileSize = "medium"
    @AppStorage(Prefs.transport) private var transport = "auto"
    @AppStorage(Prefs.openAt) private var openAt = "storage"

    var body: some View {
        Form {
            Section("Look") {
                Picker("Appearance", selection: $appearance) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                .pickerStyle(.segmented)
                .onChange(of: appearance) { Prefs.applyAppearance($0) }
                Picker("Default view", selection: $browser.viewMode) {
                    Text("Grid").tag(Browser.ViewMode.grid)
                    Text("List").tag(Browser.ViewMode.list)
                }
                Picker("Tile size", selection: $tileSize) {
                    Text("Small").tag("small")
                    Text("Medium").tag("medium")
                    Text("Large").tag("large")
                }
            }
            Section("Files") {
                Picker("Sort files", selection: $browser.sortNewest) {
                    Text("Newest first").tag(true)
                    Text("By name").tag(false)
                }
                Toggle("Show hidden files", isOn: $browser.showHidden)
            }
            Section {
                Picker("Preferred connection", selection: $transport) {
                    Text("Automatic (ADB when available)").tag("auto")
                    Text("ADB").tag(Transport.adb.rawValue)
                    Text("MTP").tag(Transport.mtp.rawValue)
                }
                Picker("Open phones at", selection: $openAt) {
                    Text("Main storage").tag("storage")
                    Text("Camera photos").tag("camera")
                }
            } header: {
                Text("Phones")
            } footer: {
                Text("Applies the next time a phone connects. The toolbar switch still changes the connection at any time.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct CopySettings: View {
    @AppStorage(Prefs.copyFolder) private var copyFolder = ""
    @AppStorage(Prefs.revealAfterCopy) private var reveal = false
    @AppStorage(Prefs.autoplay) private var autoplay = true

    var body: some View {
        Form {
            Section("Copy to Mac") {
                LabeledContent("Save to") {
                    HStack {
                        Text(Browser.downloadsFolder.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                            .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                        Button("Choose…", action: choose)
                        if !copyFolder.isEmpty {
                            Button("Use Downloads") { copyFolder = "" }
                        }
                    }
                }
                Toggle("Show in Finder after copying", isOn: $reveal)
            }
            Section("Viewer") {
                Toggle("Play videos as soon as the big viewer opens", isOn: $autoplay)
                Text("The side preview never autoplays, so clicking through files stays quiet.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = Browser.downloadsFolder
        panel.prompt = "Use This Folder"
        if panel.runModal() == .OK, let url = panel.url { copyFolder = url.path }
    }
}

private struct CacheSettings: View {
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
        .fixedSize(horizontal: false, vertical: true)
        .task {
            // Live while the tab is open: thumbnails arrive as you browse.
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

private struct AboutSettings: View {
    private static let repo = URL(string: "https://github.com/skhahehe/Andromax")!

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty || build == short ? "Version \(short)" : "Version \(short) (\(build))"
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("ANDROMAX").font(Theme.display(28))
                        Text(version).foregroundStyle(.secondary).monospacedDigit()
                        Text("Wired file transfer between your Mac and any Android phone. Free and open source, forever.")
                            .font(.callout).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
            }
            Section("Developer") {
                LabeledContent("Made by", value: "Sarmad Durrani")
                LabeledContent("GitHub") {
                    Link("github.com/skhahehe", destination: URL(string: "https://github.com/skhahehe")!)
                }
            }
            Section("Project") {
                Link("Source code", destination: Self.repo)
                Link("Report an issue or a phone that doesn't work", destination: Self.repo.appendingPathComponent("issues/new"))
                Link("What's new (changelog)", destination: Self.repo.appendingPathComponent("blob/main/CHANGELOG.md"))
                Link("All releases", destination: Self.repo.appendingPathComponent("releases"))
            }
            Section("License and credits") {
                Text("Andromax is released under the GNU General Public License v3.0.")
                Text("Uses libmtp and libusb (LGPL-2.1). adb comes from Google's Android SDK Platform-Tools, downloaded on first run.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }
}
