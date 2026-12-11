import SwiftUI

@main
struct AccessCardNFCApp: App {
    @StateObject private var cardStore = CardStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(cardStore)
        }
    }
}
