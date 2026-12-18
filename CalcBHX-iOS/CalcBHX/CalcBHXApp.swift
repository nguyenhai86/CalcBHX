import SwiftUI

@main
struct CalcBHXApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var priceVM = PriceCalculatorViewModel()
    @StateObject private var barcodeStore = BarcodeStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(settings)
                .environmentObject(priceVM)
                .environmentObject(barcodeStore)
                .preferredColorScheme(settings.darkMode ? .dark : .light)
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        settings.applyIdleTimer()
                    }
                }
        }
    }
}
