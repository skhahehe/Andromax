import AppKit

/// Settings keys and their defaults; read with UserDefaults or @AppStorage.
enum Prefs {
    static let appearance = "appearance"          // "system", "light", "dark"
    static let tileSize = "tileSize"              // "small", "medium", "large"
    static let sortNewest = "sortNewest"
    static let showHidden = "showHidden"
    static let transport = "preferredTransport"   // "auto", "ADB", "MTP"
    static let openAt = "openAt"                  // "storage", "camera"
    static let copyFolder = "copyFolder"          // a folder path; empty means Downloads
    static let revealAfterCopy = "revealAfterCopy"
    static let autoplay = "autoplay"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            appearance: "system", tileSize: "medium", sortNewest: true, showHidden: false,
            transport: "auto", openAt: "storage", copyFolder: "", revealAfterCopy: false, autoplay: true,
        ])
    }

    /// Sets every window at once; the theme's colours follow it.
    static func applyAppearance(_ value: String) {
        switch value {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: NSApp.appearance = nil
        }
    }

    static func tileMinimum(_ value: String) -> CGFloat {
        switch value {
        case "small": return 84
        case "large": return 168
        default: return 112
        }
    }
}
