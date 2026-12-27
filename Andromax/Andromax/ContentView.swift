import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: DeviceStore
    @EnvironmentObject private var browser: Browser
    @State private var selectedID: String?

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $selectedID)
                .navigationSplitViewColumnWidth(min: 210, ideal: 232, max: 300)
        } detail: {
            HStack(spacing: 0) {
                BrowserView()
                Rectangle().fill(Theme.hairline).frame(width: 1)
                CopiesColumn().frame(width: 340)
            }
            .overlay {
                if let item = browser.viewing { Viewer(item: item) }
            }
        }
        .onAppear {
            store.start()
            sync()
        }
        .onChange(of: store.devices) { _ in sync() }
        .onChange(of: selectedID) { _ in sync() }
    }

    /// Keeps a phone selected whenever one is connected, so plugging in is all it takes.
    private func sync() {
        if !store.devices.contains(where: { $0.id == selectedID }) {
            selectedID = store.devices.first?.id
        }
        browser.show(store.devices.first { $0.id == selectedID })
    }
}

struct SidebarView: View {
    @EnvironmentObject private var store: DeviceStore
    @EnvironmentObject private var browser: Browser
    @Binding var selection: String?

    /// Where Android keeps things; later entries are fallbacks for phones that differ.
    private static let shortcuts: [(name: String, paths: [[String]])] = [
        ("Phone", [[]]),
        ("Camera", [["DCIM", "Camera"]]),
        ("Screenshots", [["Pictures", "Screenshots"], ["DCIM", "Screenshots"]]),
        ("Download", [["Download"]]),
        ("Documents", [["Documents"]]),
        ("WhatsApp Images", [["Android", "media", "com.whatsapp", "WhatsApp", "Media", "WhatsApp Images"], ["WhatsApp", "Media", "WhatsApp Images"]]),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let device = browser.device {
                    PhoneHeader(device: device)
                    if browser.transport != nil && browser.problem == nil {
                        folders
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("NO PHONE").font(Theme.display(30)).foregroundStyle(Color(hex: 0x6B7178))
                        Text("Plug in an Android phone with a USB cable. It shows up here.")
                            .font(.system(size: 12)).foregroundStyle(Theme.slate)
                    }
                    .padding(14)
                }
                if store.devices.count > 1 { otherPhones }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.panel)
        .safeAreaInset(edge: .bottom) { adbNote }
    }

    private var folders: some View {
        VStack(alignment: .leading, spacing: 2) {
            FieldLabel("Folders").padding(.horizontal, 8).padding(.bottom, 6)
            ForEach(Self.shortcuts, id: \.name) { shortcut in
                let current = isCurrent(shortcut.paths)
                Button { browser.go(to: shortcut.paths) } label: {
                    Text(shortcut.name)
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 6).fill(current ? Theme.ink : .clear))
                        .foregroundStyle(current ? Color.white : Theme.ink)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 12)
    }

    private func isCurrent(_ paths: [[String]]) -> Bool {
        // Highlight the click straight away, not when the folder finishes loading.
        if let opening = browser.opening {
            return paths.contains { ($0.last ?? browser.device?.name) == opening }
        }
        guard !browser.crumbs.isEmpty else { return false }
        let here = browser.crumbs.dropFirst().map { $0.name.lowercased() }
        return paths.contains { $0.map { $0.lowercased() } == here }
    }

    private var otherPhones: some View {
        VStack(alignment: .leading, spacing: 2) {
            FieldLabel("Phones").padding(.horizontal, 8).padding(.bottom, 6)
            ForEach(store.devices) { device in
                Button { selection = device.id } label: {
                    HStack {
                        Text(device.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        Spacer()
                        Text(device.statusText ?? device.transports.map(\.rawValue).joined(separator: " · "))
                            .font(.system(size: 11)).foregroundStyle(Theme.steel)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 6).stroke(selection == device.id ? Theme.ink : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .overlay(alignment: .top) { Rectangle().fill(Theme.rule).frame(height: 1) }
    }

    @ViewBuilder
    private var adbNote: some View {
        if store.adbInstalling {
            HStack(spacing: 6) {
                ProgressView().controlSize(.mini)
                Text("Setting up ADB (first run)…")
            }
            .font(.caption).foregroundStyle(Theme.slate)
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        } else if store.adbMissing {
            Text("Couldn't set up ADB (no internet?), so only MTP (File Transfer mode) is available. Restart Andromax to try again.")
                .font(.caption).foregroundStyle(Theme.slate)
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Name, connection, free space, battery and a storage bar, as the phone reports them.
private struct PhoneHeader: View {
    @EnvironmentObject private var browser: Browser
    let device: PhoneDevice

    var body: some View {
        let status = browser.status
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(device.name.uppercased()).font(Theme.display(30)).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 6)
                if let transport = browser.transport {
                    HStack(spacing: 5) {
                        Circle().fill(Theme.ok).frame(width: 7, height: 7)
                        Text(transport.rawValue).font(.system(size: 11, weight: .semibold)).tracking(0.6)
                    }
                    .help("Connected over \(transport.rawValue)")
                }
            }
            HStack(spacing: 0) {
                figure("Free", status.freeBytes.map(Format.bytes) ?? "—")
                Rectangle().fill(Theme.rule).frame(width: 1)
                figure("Battery", status.batteryPercent.map { "\($0)%" } ?? "—", charging: status.charging == true).padding(.leading, 10)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
            .overlay(alignment: .top) { Rectangle().fill(Theme.rule).frame(height: 1).padding(.top, 12) }

            if let free = status.freeBytes, let total = status.totalBytes, total > 0 {
                InkBar(fraction: Double(total - free) / Double(total))
                    .overlay(Rectangle().stroke(Theme.ink, lineWidth: 1))
                    .padding(.top, 10)
                    .accessibilityLabel("\(Format.bytes(total - free)) used of \(Format.bytes(total))")
                Text("\(Format.bytes(total - free)) used of \(Format.bytes(total))")
                    .font(.system(size: 11)).foregroundStyle(Theme.steel).padding(.top, 5)
            }
        }
        .padding(EdgeInsets(top: 16, leading: 14, bottom: 12, trailing: 14))
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.rule).frame(height: 1) }
    }

    private func figure(_ label: String, _ value: String, charging: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FieldLabel(label)
            HStack(spacing: 3) {
                Text(value).font(Theme.display(22, .semibold)).monospacedDigit()
                if charging { Image(systemName: "bolt.fill").font(.system(size: 11)).accessibilityLabel("Charging") }
            }
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
