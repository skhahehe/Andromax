import SwiftUI

/// The boarding-pass look: ink on light panels, one alert yellow, condensed figures.
enum Theme {
    // Each colour has a light and a dark value; the dark side keeps the same ink-and-yellow world.
    static let ink = Color(light: 0x0B0D10, dark: 0xECEEF0)
    static let slate = Color(light: 0x3F444A, dark: 0xB4BAC1)
    static let steel = Color(light: 0x4E545B, dark: 0x9AA1A9)
    static let muted = Color(light: 0x6B7178, dark: 0x7E858D)
    static let panel = Color(light: 0xE6E8EB, dark: 0x1C2127)
    static let chrome = Color(light: 0xF4F5F6, dark: 0x15181C)
    static let surface = Color(light: 0xFFFFFF, dark: 0x0F1215)
    static let hairline = Color(light: 0xD0D4D8, dark: 0x2C3238)
    static let divider = Color(light: 0xE1E4E7, dark: 0x262B31)
    static let rule = Color(light: 0xC9CED3, dark: 0x343B42)
    static let control = Color(light: 0xB9BEC4, dark: 0x3A4148)
    /// Text on an ink fill (selected rows, primary buttons).
    static let inverse = Color(light: 0xFFFFFF, dark: 0x0B0D10)
    static let alert = Color(hex: 0xFFD400)
    /// Text on the yellow stays dark in both modes.
    static let onAlert = Color(hex: 0x0B0D10)
    /// Photos and videos always sit on black.
    static let stage = Color(hex: 0x0B0D10)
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
    /// Follows the window's appearance (System, Light or Dark in Settings).
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        })
    }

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
    var track = Theme.surface
    var fill = Theme.ink
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(track)
                Rectangle().fill(fill).frame(width: geo.size.width * min(max(fraction ?? 0, 0), 1))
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
            .background(RoundedRectangle(cornerRadius: 6).fill(primary ? Theme.ink : Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(primary ? Theme.ink : Theme.control))
            .foregroundStyle(primary ? Theme.inverse : Theme.ink)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
