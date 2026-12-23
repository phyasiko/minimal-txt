import Combine
import Foundation

/// 从文件 App / 分享进来时，URL 先落在这里，等 RootView 消费。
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
