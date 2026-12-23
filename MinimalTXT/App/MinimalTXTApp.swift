import SwiftUI

@main
struct MinimalTXTApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = NoteStore()

    var body: some Scene {
        WindowGroup {
            RootView(store: store)
        }
    }
}
