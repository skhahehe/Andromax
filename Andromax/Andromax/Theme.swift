import SwiftUI

/// The boarding-pass look: ink on light panels, one alert yellow, condensed figures.
enum Theme {
    static let ink = Color(hex: 0x0B0D10)
    static let slate = Color(hex: 0x3F444A)
    static let steel = Color(hex: 0x4E545B)
    static let panel = Color(hex: 0xE6E8EB)
    static let chrome = Color(hex: 0xF4F5F6)
    static let hairline = Color(hex: 0xD0D4D8)
    static let rule = Color(hex: 0xC9CED3)
    static let alert = Color(hex: 0xFFD400)
    static let ok = Color(hex: 0x1E9E55)
    static let danger = Color(hex: 0xC2410C)

    /// shortcut: SF condensed stands in for Barlow Condensed; bundle the OFL font if the look needs it.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight).width(.condensed)
    }

    static let label = Font.system(size: 11, weight: .bold)

    /// Kind-coloured tiles stand in for thumbnails, which MTP can't fetch quickly for big folders.
    static let tiles: [Color] = [0x55708A, 0x7E6550, 0x5B7A62, 0x6C5D7E, 0x857650, 0x4F7777, 0x626486, 0x86585A].map { Color(hex: $0) }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Small caps-style field label used across the pass and the board.
struct FieldLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).font(Theme.label).tracking(0.9).foregroundStyle(Theme.steel)
    }
}

/// A one-pixel ink bar; `fraction` nil draws an empty track.
struct InkBar: View {
    var fraction: Double?
    var height: CGFloat = 6
    var track = Color.white
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(track)
                Rectangle().fill(Theme.ink).frame(width: geo.size.width * min(max(fraction ?? 0, 0), 1))
            }
        }
        .frame(height: height)
    }
}

/// Ink-and-white push button; `primary` fills it with ink.
struct PassButtonStyle: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: primary ? .semibold : .regular))
            .padding(.horizontal, 11)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 6).fill(primary ? Theme.ink : .white))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(primary ? Theme.ink : Color(hex: 0xB9BEC4)))
            .foregroundStyle(primary ? Color.white : Theme.ink)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
