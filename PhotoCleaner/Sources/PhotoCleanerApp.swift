import SwiftUI

@main
struct PhotoCleanerApp: App {
    @StateObject private var session = CleanerSession()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .preferredColorScheme(.dark)
                .task { await session.load() }
        }
    }
}
