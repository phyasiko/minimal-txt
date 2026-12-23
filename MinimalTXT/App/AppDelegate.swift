import UIKit
import Combine

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if let url = launchOptions?[.url] as? URL {
            ImportInbox.shared.receive(url)
        }
        return true
    }

    func application(
        _ application: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        ImportInbox.shared.receive(url)
        return true
    }
}

final class ImportInbox: ObservableObject {
    static let shared = ImportInbox()
    @Published var url: URL?

    private init() {}

    func receive(_ url: URL) {
        DispatchQueue.main.async { [weak self] in
            self?.url = url
        }
    }
}
