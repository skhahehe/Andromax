import SwiftUI

@main
struct AndromaxApp: App {
    @StateObject private var store = DeviceStore()
    @StateObject private var browser = Browser()

    var body: some Scene {
        Window("Andromax", id: "main") {
            ContentView()
                .environmentObject(store)
                .environmentObject(browser)
                .preferredColorScheme(.light)
                .frame(minWidth: 1040, minHeight: 560)
        }
        .defaultSize(width: 1360, height: 820)
    }
}
