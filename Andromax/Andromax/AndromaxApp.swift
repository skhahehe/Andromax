import SwiftUI

@main
struct AndromaxApp: App {
    @StateObject private var store = DeviceStore()
    @StateObject private var browser = Browser()

    init() {
        Prefs.registerDefaults()
        // Leftovers from a crash, then everything temporary again on the way out.
        Cache.clearTemporary()
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { _ in
            Cache.clearTemporary()
        }
    }

    var body: some Scene {
        Window("Andromax", id: "main") {
            ContentView()
                .environmentObject(store)
                .environmentObject(browser)
                .frame(minWidth: 1040, minHeight: 560)
                .onAppear { Prefs.applyAppearance(UserDefaults.standard.string(forKey: Prefs.appearance) ?? "system") }
        }
        .defaultSize(width: 1360, height: 820)

        Settings {
            SettingsView()
                .environmentObject(browser)
        }
    }
}
