import SwiftUI

@main
struct HouseTestsApp: App {
    @StateObject private var store = RunStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(store)
        }
    }
}
