import SwiftUI
import UniformTypeIdentifiers
import QuickLook

struct BrowserView: View {
    @EnvironmentObject fileprivate var browser: Browser

    @AppStorage(Prefs.tileSize) private var tileSize = "medium"
    @State private var dropTargeted = false
    @State private var showNewFolder = false
    @State private var folderName = ""
    @State private var renameTarget: RemoteItem?
    @State private var renameText = ""
    @State private var deleteTargets: [RemoteItem] = []

    var body: some View {
        VStack(spacing: 0) {
            if browser.device != nil, browser.transport != nil {
                PathBar()
                Rectangle().fill(Theme.divider).frame(height: 1)
                if !browser.newItems.isEmpty && !browser.newDismissed { newStrip }
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay {
                    if dropTargeted && browser.canModify { dropOverlay }
                }
            Rectangle().fill(Theme.divider).frame(height: 1)
            BottomBar()
        }
        .background(Theme.surface)
        .navigationTitle(browser.crumbs.last?.name ?? browser.device?.name ?? "Andromax")
        .toolbar { toolbar }
        .searchable(text: $browser.search, prompt: "Search this folder")
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted, perform: handleDrop)
        .alert("New Folder", isPresented: $showNewFolder) {
            TextField("Name", text: $folderName)
            Button("Create") { browser.makeFolder(named: folderName) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Rename", isPresented: presence(of: $renameTarget), presenting: renameTarget) { item in
            TextField("Name", text: $renameText)
            Button("Rename") { browser.rename(item, to: renameText) }
            Button("Cancel", role: .cancel) {}
        }
        .alert(deleteTitle, isPresented: Binding(get: { !deleteTargets.isEmpty }, set: { if !$0 { deleteTargets = [] } })) {
            Button("Delete", role: .destructive) { browser.delete(deleteTargets) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes \(deleteTargets.count == 1 ? "it" : "them") from the phone immediately. It can't be undone.")
        }
        .alert("Replace existing items?", isPresented: presence(of: $browser.conflict), presenting: browser.conflict) { conflict in
            Button("Replace") { browser.resolve(conflict, replace: true) }
            Button("Skip Existing") { browser.resolve(conflict, replace: false) }
            Button("Cancel", role: .cancel) {}
        } message: { conflict in
            Text(conflict.clashing.count == 1
                 ? "“\(conflict.clashing[0])” already exists in this folder on the phone."
                 : "\(conflict.clashing.count) items with the same names already exist in this folder on the phone.")
        }
        .alert("Andromax", isPresented: presence(of: $browser.alertMessage), presenting: browser.alertMessage) { _ in
            Button("OK", role: .cancel) {}
        } message: { message in
            Text(message)
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if let device = browser.device {
            if browser.transport == nil {
                BigStep(label: "Step 2 of 2", title: waitingTitle(device), text: waitingSteps(device))
            } else if let problem = browser.problem {
                BigStep(label: "Couldn't open the phone", title: "TRY\nAGAIN", text: problem) {
                    Button("Try Again") { browser.retry() }.buttonStyle(PassButtonStyle(primary: true))
                }
            } else if browser.isLoading && browser.items.isEmpty {
                BigStep(label: "Step 2 of 2", title: "OPENING\n\(device.name.uppercased())", text: "Reading the phone's storage. Big phones take a few seconds the first time.")
            } else if browser.visibleItems.isEmpty && !browser.isLoading {
                if browser.search.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\((browser.crumbs.last?.name ?? "This folder").uppercased()) IS EMPTY").font(Theme.display(44))
                        Text(browser.canModify ? "Drop files here to copy them to this folder on your \(device.name)." : "Nothing here.")
                            .font(.system(size: 14)).foregroundStyle(Theme.slate)
                    }
                    .padding(.horizontal, 40)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .overlay(Rectangle().stroke(Theme.ink, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    .padding(18)
                } else {
                    Text("Nothing in \(browser.crumbs.last?.name ?? "this folder") matches “\(browser.search)”.")
                        .font(.system(size: 14)).foregroundStyle(Theme.slate)
                        .padding(.vertical, 60).padding(.horizontal, 18)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            } else if browser.viewMode == .grid && !browser.atRoots {
                fileGrid
            } else {
                fileTable
            }
        } else {
            BigStep(label: "Step 1 of 2", title: "PLUG IN\nA PHONE", text: "Any Android phone and any USB cable. Unlock it and choose File Transfer in the USB notification. Andromax opens it here as soon as it's connected.")
        }
    }

    private var fileGrid: some View {
        let folders = browser.visibleItems.filter(\.isDirectory)
        let files = browser.visibleItems.filter { !$0.isDirectory }
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !folders.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 6)], spacing: 6) {
                        ForEach(folders) { item in
                            FolderChip(item: item, selected: browser.selection.contains(item.id), query: browser.search)
                                .modifier(TileActions(item: item, view: self))
                        }
                    }
                }
                if !files.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Prefs.tileMinimum(tileSize)), spacing: 6)], spacing: 10) {
                        ForEach(files) { item in
                            Tile(item: item, selected: browser.selection.contains(item.id), isNew: browser.isNew(item),
                                 query: browser.search, thumbnails: browser.thumbnails)
                                .modifier(TileActions(item: item, view: self))
                        }
                    }
                }
            }
            .padding(EdgeInsets(top: 14, leading: 18, bottom: 14, trailing: 18))
        }
        .background(Theme.surface)
        .contextMenu { contextMenu(for: []) }
        .onDeleteCommand {
            if !browser.selectedItems.isEmpty { deleteTargets = browser.selectedItems }
        }
    }

    fileprivate struct TileActions: ViewModifier {
        let item: RemoteItem
        let view: BrowserView

        func body(content: Content) -> some View {
            content
                // One recogniser so a single click selects at once instead of waiting out the double-click delay.
                .onTapGesture {
                    if (NSApp.currentEvent?.clickCount ?? 1) >= 2 { view.primary(item) } else { view.pick(item) }
                }
                // VoiceOver and other assistive tools press instead of tapping.
                .accessibilityAction { view.pick(item) }
                .accessibilityAction(named: item.isDirectory ? "Open" : "Look Closer") { view.primary(item) }
                .onDrag { view.dragProvider(for: item) ?? NSItemProvider() }
                .contextMenu {
                    view.contextMenu(for: view.browser.selection.contains(item.id) ? view.browser.selectedItems : [item])
                }
        }
    }

    /// Click selects, Command-click adds or removes, Shift-click extends to the clicked tile.
    fileprivate func pick(_ item: RemoteItem) {
        let flags = NSEvent.modifierFlags
        if flags.contains(.command) {
            if browser.selection.contains(item.id) { browser.selection.remove(item.id) } else { browser.selection.insert(item.id) }
        } else if flags.contains(.shift), let anchor = browser.visibleItems.firstIndex(where: { browser.selection.contains($0.id) }),
                  let target = browser.visibleItems.firstIndex(of: item) {
            browser.selection = Set(browser.visibleItems[min(anchor, target)...max(anchor, target)].map(\.id))
        } else {
            browser.selection = [item.id]
        }
    }

    fileprivate func primary(_ item: RemoteItem) {
        if item.isDirectory {
            browser.open(item)
        } else {
            // Look before you copy: files open in the viewer, which has Copy to Mac.
            browser.selection = [item.id]
            browser.viewing = item
        }
    }

    private var newStrip: some View {
        let fresh = browser.newItems
        let total = fresh.reduce(Int64(0)) { $0 + $1.size }
        return HStack(spacing: 12) {
            Text("\(fresh.count) NEW").font(Theme.display(15)).tracking(0.6)
                .padding(.horizontal, 7).padding(.vertical, 1).background(Theme.alert).foregroundStyle(Theme.onAlert)
            Text("since you last connected\(browser.newSince.map { ", \(Format.date.string(from: $0))" } ?? "") · \(Format.bytes(total))")
                .font(.system(size: 13)).foregroundStyle(Theme.slate).lineLimit(1)
            Spacer()
            Button("Copy to Mac") {
                browser.download(fresh, to: Browser.downloadsFolder)
                browser.newDismissed = true
            }
            .buttonStyle(PassButtonStyle(primary: true))
            Button("Not now") { browser.newDismissed = true }.buttonStyle(PassButtonStyle())
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.divider).frame(height: 1) }
    }

    private var dropOverlay: some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel("Drop to copy").foregroundStyle(Theme.ink)
            Text("MAC → \((browser.device?.name ?? "PHONE").uppercased())").font(Theme.display(64)).lineLimit(1).minimumScaleFactor(0.4)
            Text("into \(browser.crumbs.last?.name ?? "this folder")\(browser.status.freeBytes.map { " · \(Format.bytes($0)) free" } ?? "")")
                .font(.system(size: 14))
        }
        .padding(.horizontal, 48)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Theme.alert.opacity(0.14))
        .overlay(Rectangle().stroke(Theme.ink, lineWidth: 2))
        .padding(10)
        .allowsHitTesting(false)
    }

    private func preview() {
        if browser.viewing != nil {
            browser.cancelPreviews()
            browser.viewing = nil
        } else if let item = browser.selectedItems.first(where: { !$0.isDirectory }) {
            browser.viewing = item
        }
    }

    private var fileTable: some View {
        Table(of: RemoteItem.self, selection: $browser.selection, sortOrder: $browser.sortOrder) {
            TableColumn("Name", value: \.name) { item in
                HStack(spacing: 8) {
                    Image(systemName: browser.atRoots ? "internaldrive.fill" : item.symbol)
                        .foregroundStyle(item.isDirectory ? Theme.ink : Theme.steel)
                        .frame(width: 18)
                    Text(highlighted(item.name, browser.search)).lineLimit(1).truncationMode(.middle)
                    if browser.isNew(item) {
                        Text("NEW").font(Theme.display(12)).tracking(0.6).padding(.horizontal, 4).background(Theme.alert).foregroundStyle(Theme.onAlert)
                    }
                }
            }
            TableColumn("Size", value: \.size) { item in
                Text(item.sizeText).foregroundStyle(Theme.slate).monospacedDigit()
            }
            .width(min: 70, ideal: 100, max: 160)
            TableColumn("Modified", value: \.modifiedSort) { item in
                Text(item.modifiedText).foregroundStyle(Theme.slate)
            }
            .width(min: 120, ideal: 170, max: 240)
        } rows: {
            ForEach(browser.visibleItems) { item in
                TableRow(item).itemProvider { dragProvider(for: item) }
            }
        }
        .scrollContentBackground(.hidden)
        .plainRows()
        .background(Theme.surface)
        .contextMenu(forSelectionType: RemoteItem.ID.self) { ids in
            contextMenu(for: browser.items.filter { ids.contains($0.id) })
        } primaryAction: { ids in
            if let item = browser.items.first(where: { ids.contains($0.id) }) { primary(item) }
        }
        .onDeleteCommand {
            if !browser.selectedItems.isEmpty { deleteTargets = browser.selectedItems }
        }
    }

    @ViewBuilder
    fileprivate func contextMenu(for targets: [RemoteItem]) -> some View {
        if browser.atRoots {
            if let first = targets.first { Button("Open") { browser.open(first) } }
        } else if targets.isEmpty {
            Button("New Folder…") { beginNewFolder() }
            Button("Copy Files to Phone…") { chooseUploads() }
            Button("Refresh") { browser.refresh() }
        } else {
            if targets.count == 1, let item = targets.first, item.isDirectory {
                Button("Open") { browser.open(item) }
                Divider()
            }
            Button("Copy to Downloads") { browser.download(targets, to: Browser.downloadsFolder) }
            Button("Copy to…") { chooseDestination(for: targets, move: false) }
            Button("Move to Mac…") { chooseDestination(for: targets, move: true) }
            Divider()
            if targets.count == 1, let item = targets.first {
                Button("Rename…") {
                    renameText = item.name
                    renameTarget = item
                }
            }
            Button("Delete…", role: .destructive) { deleteTargets = targets }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button(action: browser.goUp) {
                Label("Back", systemImage: "chevron.left")
            }
            .disabled(browser.atRoots)
            .keyboardShortcut(.upArrow, modifiers: .command)
            .help("Go to the enclosing folder")
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if let device = browser.device, device.transports.count > 1, let current = browser.transport {
                Picker("Connection", selection: Binding(get: { current }, set: { browser.choose($0) })) {
                    ForEach(device.transports) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .help("ADB is faster; MTP works without USB debugging")
            }
            Picker("View", selection: $browser.viewMode) {
                Label("Grid", systemImage: "square.grid.2x2").tag(Browser.ViewMode.grid)
                Label("List", systemImage: "list.bullet").tag(Browser.ViewMode.list)
            }
            .pickerStyle(.segmented)
            .help("Show as grid or list")

            Button(action: preview) {
                Label("Look Closer", systemImage: "eye")
            }
            .disabled(browser.viewing == nil && !browser.selectedItems.contains { !$0.isDirectory })
            .keyboardShortcut(.space, modifiers: [])
            .help("Expand the selected file (Space)")

            Button(action: beginNewFolder) {
                Label("New Folder", systemImage: "folder.badge.plus")
            }
            .disabled(!browser.canModify)
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .help("New folder")

            Button(action: chooseUploads) {
                Label("Copy to Phone", systemImage: "square.and.arrow.up")
            }
            .disabled(!browser.canModify)
            .help("Copy files from this Mac to the phone")

            Button {
                browser.download(browser.selectedItems, to: Browser.downloadsFolder)
            } label: {
                Label("Copy to Mac", systemImage: "square.and.arrow.down")
            }
            .disabled(browser.selectedItems.isEmpty)
            .help("Copy the selection to Downloads")

            Menu {
                Toggle("Show Hidden Files", isOn: $browser.showHidden)
                Button("Refresh") { browser.refresh() }
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(browser.transport == nil)
            } label: {
                Label("More", systemImage: "ellipsis.circle")
            }
        }
    }

    // MARK: - Actions

    private var deleteTitle: String {
        deleteTargets.count == 1 ? "Delete “\(deleteTargets[0].name)”?" : "Delete \(deleteTargets.count) items?"
    }

    private func beginNewFolder() {
        folderName = "New Folder"
        showNewFolder = true
    }

    private func chooseUploads() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Copy to Phone"
        if panel.runModal() == .OK { browser.upload(panel.urls) }
    }

    private func chooseDestination(for targets: [RemoteItem], move: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = Browser.downloadsFolder
        panel.prompt = move ? "Move Here" : "Copy Here"
        panel.message = move ? "The originals are deleted from the phone after they have been copied." : ""
        if panel.runModal() == .OK, let folder = panel.url {
            browser.download(targets, to: folder, deleteAfterwards: move)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard browser.canModify else { return false }
        var urls: [URL] = []
        let group = DispatchGroup()
        for provider in providers {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                DispatchQueue.main.async {
                    if let url, url.isFileURL { urls.append(url) }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) {
            if !urls.isEmpty { browser.upload(urls) }
        }
        return true
    }

    /// Lets a file be dragged straight to Finder; the copy starts when it is dropped.
    fileprivate func dragProvider(for item: RemoteItem) -> NSItemProvider? {
        guard !browser.atRoots, !item.isDirectory else { return nil }
        let provider = NSItemProvider()
        provider.suggestedName = item.name
        let type = UTType(filenameExtension: (item.name as NSString).pathExtension) ?? .data
        provider.registerFileRepresentation(forTypeIdentifier: type.identifier, fileOptions: [], visibility: .all) { completion in
            let progress = Progress(totalUnitCount: 1)
            Task { @MainActor in
                do {
                    completion(try await browser.fetchForDrag(item), false, nil)
                } catch {
                    completion(nil, false, error)
                }
                progress.completedUnitCount = 1
            }
            return progress
        }
        return provider
    }

    private func waitingTitle(_ device: PhoneDevice) -> String {
        device.adbState == "unauthorized" ? "TAP ALLOW\nON THE PHONE" : "UNLOCK\nTHE PHONE"
    }

    private func waitingSteps(_ device: PhoneDevice) -> String {
        if device.adbState == "unauthorized" {
            return "Unlock it and tap Allow on “Allow USB debugging?”. No prompt? Replug the cable, or choose File Transfer in the USB notification instead."
        }
        return "Then choose File Transfer in the USB notification. Still nothing? Unplug the cable and plug it back in."
    }

    private func presence<Value>(of value: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}

// MARK: - Pieces

private extension View {
    /// Striped rows look busy on pure black; the modifier only exists on macOS 14 and later.
    @ViewBuilder
    func plainRows() -> some View {
        if #available(macOS 14.0, *) {
            alternatingRowBackgrounds(.disabled)
        } else {
            self
        }
    }
}

/// One next step at a time, said big.
private struct BigStep<Accessory: View>: View {
    let label: String
    let title: String
    let text: String
    @ViewBuilder var accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel(label)
            Text(title).font(Theme.display(84)).lineSpacing(-12).minimumScaleFactor(0.5).lineLimit(3)
            Text(text).font(.system(size: 15)).foregroundStyle(Theme.slate).lineSpacing(3)
                .frame(maxWidth: 440, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            accessory.padding(.top, 6)
        }
        .padding(.horizontal, 56)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

extension BigStep where Accessory == EmptyView {
    init(label: String, title: String, text: String) {
        self.init(label: label, title: title, text: text) { EmptyView() }
    }
}

/// A file as a tile: kind colour, kind mark, and the NEW tag when it arrived since last time.
private struct Tile: View {
    let item: RemoteItem
    let selected: Bool
    let isNew: Bool
    let query: String
    let thumbnails: Thumbnails
    @State private var image: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Theme.tiles[abs(item.name.hashValue) % Theme.tiles.count])
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if let image {
                            Image(nsImage: image).resizable().scaledToFill()
                                .overlay {
                                    if PhoneStream.isVideo(item) {
                                        Image(systemName: "play.circle.fill").font(.system(size: 28))
                                            .foregroundStyle(.white.opacity(0.9)).shadow(radius: 3)
                                    }
                                }
                        } else {
                            mark
                        }
                    }
                    .clipped()
                if isNew {
                    Text("NEW").font(Theme.display(12)).tracking(0.7).padding(.horizontal, 5).background(Theme.alert).foregroundStyle(Theme.onAlert)
                }
            }
            .overlay(Rectangle().stroke(Theme.ink, lineWidth: selected ? 3 : 0))
            Text(highlighted(item.name, query))
                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                .lineLimit(1).truncationMode(.middle)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name + (isNew ? ", new" : ""))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .task(id: item.id) {
            image = thumbnails.cached(item)
            guard image == nil else { return }
            // Lazy: a tile that's only scrolled past never starts a phone read.
            try? await Task.sleep(nanoseconds: 150_000_000)
            guard !Task.isCancelled else { return }
            image = await thumbnails.load(item)
        }
    }

    @ViewBuilder
    private var mark: some View {
        let ext = (item.name as NSString).pathExtension.uppercased()
        if item.isDirectory {
            Image(systemName: "folder.fill").font(.system(size: 30)).foregroundStyle(Theme.ink)
        } else if item.symbol == "photo.fill" || item.symbol == "film.fill" {
            Image(systemName: item.symbol == "film.fill" ? "play.circle.fill" : "photo").font(.system(size: 28)).foregroundStyle(.white.opacity(0.85))
        } else {
            Text(ext.isEmpty ? "FILE" : String(ext.prefix(4))).font(Theme.display(26)).foregroundStyle(.white)
        }
    }
}

/// Folders take a slim row, so the photos get the space.
private struct FolderChip: View {
    let item: RemoteItem
    let selected: Bool
    let query: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "folder.fill").font(.system(size: 14))
            Text(highlighted(item.name, query)).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(selected ? Theme.ink : Theme.panel)
        .foregroundStyle(selected ? Theme.inverse : Theme.ink)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Folder \(item.name)")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Marks the search match in yellow, like a highlighter on a printed list.
private func highlighted(_ name: String, _ query: String) -> AttributedString {
    var text = AttributedString(name)
    if !query.isEmpty, let range = text.range(of: query, options: .caseInsensitive) {
        text[range].backgroundColor = Theme.alert
        text[range].foregroundColor = Theme.onAlert
    }
    return text
}

private struct PathBar: View {
    @EnvironmentObject private var browser: Browser

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                crumb(browser.device?.name ?? "Phone", symbol: "iphone", depth: 0)
                ForEach(Array(browser.crumbs.enumerated()), id: \.offset) { index, item in
                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                    crumb(item.name, symbol: nil, depth: index + 1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        .background(Theme.chrome)
    }

    private func crumb(_ title: String, symbol: String?, depth: Int) -> some View {
        let isCurrent = depth == browser.crumbs.count
        return Button {
            browser.jump(toDepth: depth)
        } label: {
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol) }
                Text(title).lineLimit(1)
            }
            .font(.callout.weight(isCurrent ? .semibold : .regular))
            .foregroundStyle(isCurrent ? Theme.ink : Theme.steel)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isCurrent)
    }
}

private struct BottomBar: View {
    @EnvironmentObject private var browser: Browser
    @State private var showDetails = false

    var body: some View {
        Group {
            if let summary = browser.summary, summary.isError {
                finished(summary)
            } else {
                status
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface)
    }

    private var status: some View {
        HStack {
            if let opening = browser.opening {
                ProgressView().controlSize(.mini)
                Text("Opening “\(opening)”…")
            } else if browser.transport != nil {
                let count = browser.visibleItems.count
                Text(browser.selection.isEmpty ? "\(count) item\(count == 1 ? "" : "s")" : "\(browser.selection.count) of \(count) selected")
            } else {
                Text("No phone connected")
            }
            Spacer()
            if let transport = browser.transport {
                Text("Connected over \(transport.rawValue)")
            }
        }
        .font(.caption)
        .foregroundStyle(Theme.slate)
    }

    private func finished(_ summary: Browser.Summary) -> some View {
        HStack(spacing: 8) {
            Image(systemName: summary.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            Text(summary.text).lineLimit(2)
            Spacer()
            if !summary.details.isEmpty {
                Button("Details") { showDetails = true }
                    .popover(isPresented: $showDetails) {
                        ScrollView {
                            Text(summary.details.joined(separator: "\n"))
                                .font(.callout)
                                .textSelection(.enabled)
                                .padding()
                                .frame(width: 380, alignment: .leading)
                        }
                        .frame(maxHeight: 260)
                    }
            }
            if !summary.reveal.isEmpty {
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(summary.reveal) }
            }
            Button {
                browser.summary = nil
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.plain)
            .help("Dismiss")
        }
        .font(.callout)
        .controlSize(.small)
    }
}
