import SwiftUI

/// Every copy is a boarding pass: the newest one on top, today's copies on the board below.
struct CopiesColumn: View {
    @EnvironmentObject private var browser: Browser

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // A single click shows the file here; Expand (or a double-click) opens the big viewer.
            if browser.viewing == nil, let file = previewed {
                PreviewPanel(item: file)
                    .padding([.horizontal, .top], 14)
            }
            Group {
                if let latest = browser.copies.first {
                    CopyPass(record: latest).id(latest.id).transition(.print)
                } else if previewed == nil {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("NO COPIES YET").font(Theme.display(26))
                        Text("Drag files onto the window to copy them to the phone, or select files and choose Copy to Mac.")
                            .font(.system(size: 13)).foregroundStyle(Theme.slate).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(EdgeInsets(top: 18, leading: 14, bottom: 18, trailing: 14))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.ink, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                }
            }
            .padding([.horizontal, .top], 14)
            .animation(.easeOut(duration: 0.22), value: browser.copies.first?.id)

            Board(rows: today)
                .padding(.top, 14)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .clipped()
        .background(Theme.chrome)
    }

    private var previewed: RemoteItem? {
        let picked = browser.selectedItems
        guard picked.count == 1, let file = picked.first, !file.isDirectory else { return nil }
        return file
    }

    private var today: [Browser.CopyRecord] {
        browser.copies.filter { Calendar.current.isDateInToday($0.started) }
    }
}

private struct PreviewPanel: View {
    @EnvironmentObject private var browser: Browser
    let item: RemoteItem

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(item.name).font(.system(size: 12, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                Button { browser.viewing = item } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
                .buttonStyle(PassButtonStyle())
                .help("Expand (Space)")
                .accessibilityLabel("Expand")
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            MediaStage(item: item, autoplay: false)
                .id(item.id)
                // Gives way first when a copy pass also needs the room.
                .frame(minHeight: 80, idealHeight: 230, maxHeight: 230)
            HStack(spacing: 8) {
                Text("\(Format.bytes(item.size)) · \(item.modifiedText)")
                    .font(.system(size: 11)).foregroundStyle(Theme.slate).lineLimit(1)
                Spacer(minLength: 4)
                Button("Copy to Mac") { browser.download([item], to: Browser.downloadsFolder) }
                    .buttonStyle(PassButtonStyle(primary: true))
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.ink))
    }
}

private struct CopyPass: View {
    @EnvironmentObject private var browser: Browser
    let record: Browser.CopyRecord

    private var live: Browser.Activity? { record.state == .copying ? browser.activity : nil }
    private var phone: String { (browser.device?.name ?? "Phone").uppercased() }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("COPY No. \(String(format: "%03d", record.id))")
                Spacer()
                Text(stateText)
            }
            .font(Theme.display(16)).tracking(0.9)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(headBackground)
            .foregroundStyle(headInk)

            HStack(alignment: .bottom, spacing: 8) {
                endpoint("From", record.toPhone ? "MAC" : phone, alignment: .leading)
                Image(systemName: "arrow.right").font(.system(size: 18, weight: .semibold)).padding(.bottom, 8)
                endpoint("To", record.toPhone ? phone : "MAC", alignment: .trailing)
            }
            .padding(EdgeInsets(top: 12, leading: 14, bottom: 10, trailing: 14))

            cells([("Files", "\(record.files)"), ("Size", record.bytes.map(Format.bytes) ?? "—"), ("Speed", live?.rate ?? "—")])
            cells([("Folder", record.folder), etaCell])

            VStack(alignment: .leading, spacing: 7) {
                InkBar(fraction: record.state == .copying ? live?.fraction : (record.state == .arrived ? 1 : nil), track: Theme.panel)
                    .accessibilityLabel("Copy progress")
                HStack(spacing: 8) {
                    Text(detail).font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 4)
                    if record.state == .copying {
                        Button("Cancel", action: browser.cancelTransfers).buttonStyle(PassButtonStyle())
                    } else if !record.reveal.isEmpty {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(record.reveal) }
                            .buttonStyle(PassButtonStyle())
                    }
                }
            }
            .padding(EdgeInsets(top: 10, leading: 14, bottom: 12, trailing: 14))
            .overlay(alignment: .top) {
                Rectangle().stroke(Theme.ink, style: StrokeStyle(lineWidth: 1, dash: [4, 3])).frame(height: 1)
            }
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.ink))
    }

    private var stateText: String {
        switch record.state {
        case .copying: return "NOW COPYING"
        case .arrived: return "ARRIVED"
        case .failed: return "DIDN'T ARRIVE"
        case .cancelled: return "CANCELLED"
        }
    }

    private var headInk: Color {
        switch record.state {
        case .copying: return Theme.onAlert
        case .arrived: return Theme.inverse
        case .failed, .cancelled: return .white
        }
    }

    private var headBackground: Color {
        switch record.state {
        case .copying: return Theme.alert
        case .arrived: return Theme.ink
        case .failed: return Theme.danger
        case .cancelled: return Theme.steel
        }
    }

    private var etaCell: (String, String) {
        guard record.state == .copying else { return ("Arrived", record.state == .arrived ? Self.clock.string(from: Date()) : "—") }
        guard let live, let total = live.totalBytes, let rate = live.bytesPerSecond, rate > 0, let fraction = live.fraction else {
            return ("Arrives in", "—")
        }
        let seconds = Int((Double(total) * (1 - fraction) / rate).rounded(.up))
        return ("Arrives in", seconds < 60 ? "\(seconds) s" : "\(seconds / 60) min \(seconds % 60) s")
    }

    private var detail: String {
        if let live { return live.count > 1 ? "\(live.index) of \(live.count) · \(live.name)" : live.name }
        return record.name
    }

    private func endpoint(_ label: String, _ value: String, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            FieldLabel(label)
            Text(value).font(Theme.display(34)).lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
    }

    private func cells(_ items: [(String, String)]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 { Rectangle().fill(Theme.divider).frame(width: 1) }
                VStack(alignment: .leading, spacing: 1) {
                    FieldLabel(item.0)
                    Text(item.1).font(.system(size: 14, weight: .semibold)).monospacedDigit().lineLimit(1).truncationMode(.middle)
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .top) { Rectangle().fill(Theme.divider).frame(height: 1) }
    }

    static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

private struct Board: View {
    let rows: [Browser.CopyRecord]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("COPIES TODAY").font(Theme.display(18)).tracking(0.7)
                Spacer()
                TimelineView(.everyMinute) { context in
                    Text(CopyPass.clock.string(from: context.date)).font(Theme.display(16, .semibold)).monospacedDigit()
                }
            }
            .padding(EdgeInsets(top: 10, leading: 14, bottom: 6, trailing: 14))
            row(Text("FILE"), Text("SIZE"), Text("STATUS"), Text("TIME"))
                .font(Theme.label).tracking(0.9).foregroundStyle(Theme.steel)
                .padding(.vertical, 4)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.rule).frame(height: 1) }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { record in
                        row(
                            Text("\(Image(systemName: record.toPhone ? "arrow.up" : "arrow.down")) \(record.name)"),
                            Text(record.bytes.map(Format.bytes) ?? "—"),
                            Text(status(record)).font(Theme.display(14)).tracking(0.5).foregroundColor(ink(record)),
                            Text(CopyPass.clock.string(from: record.started)).foregroundColor(Theme.slate)
                        )
                        .font(.system(size: 12))
                        .padding(.vertical, 8)
                        .background(record.state == .copying ? Theme.alert.opacity(0.18) : .clear)
                        .overlay(alignment: .bottom) { Rectangle().fill(Theme.divider).frame(height: 1) }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(record.toPhone ? "To phone" : "To Mac"), \(record.name), \(status(record))")
                    }
                }
            }
        }
        .overlay(alignment: .top) { Rectangle().fill(Theme.ink).frame(height: 1) }
    }

    private func row(_ name: Text, _ size: Text, _ status: Text, _ time: Text) -> some View {
        HStack(spacing: 8) {
            name.lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
            size.monospacedDigit().frame(width: 64, alignment: .leading)
            status.frame(width: 76, alignment: .leading)
            time.monospacedDigit().frame(width: 38, alignment: .leading)
        }
        .padding(.horizontal, 14)
    }

    private func status(_ record: Browser.CopyRecord) -> String {
        switch record.state {
        case .copying: return "COPYING"
        case .arrived: return "ARRIVED"
        case .failed: return "FAILED"
        case .cancelled: return "CANCELLED"
        }
    }

    private func ink(_ record: Browser.CopyRecord) -> Color {
        switch record.state {
        case .copying: return Theme.ink
        case .arrived: return Theme.ok
        case .failed: return Theme.danger
        case .cancelled: return Theme.steel
        }
    }
}

private extension AnyTransition {
    /// The pass prints down out of the slot: one short move, no bounce.
    static var print: AnyTransition {
        .asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity)
    }
}
