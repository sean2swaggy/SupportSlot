import SwiftUI

@main
struct SupportSlotApp: App {
    @State private var store = SupportSlotApp.makeStore()
    @State private var purchases = PurchaseStore()
    @State private var showSplash = true

    private static func makeStore() -> AppStore {
        #if DEBUG
        if let demo = DemoServer.makeStoreIfRequested() { return demo }   // sample data for looking at screens; debug builds only
        #endif
        return AppStore()
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView().environment(store).environment(purchases)
                if showSplash {
                    LaunchAnimationView {
                        withAnimation(.easeOut(duration: 0.3)) { showSplash = false }
                    }
                    .transition(.opacity)
                    .zIndex(1)
                }
            }
        }
    }
}
