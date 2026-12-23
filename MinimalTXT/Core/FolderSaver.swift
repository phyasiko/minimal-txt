import Foundation
import Combine

/// 「存到文件夹」：只选一次，记住 security-scoped bookmark，之后每次写入都不弹选择器。
final class FolderSaver: ObservableObject {
    static let shared = FolderSaver()

    @Published private(set) var folderName: String?

    private let defaults = UserDefaults.standard
    private let bookmarkKey = "folderBookmark.v1"
    private let nameKey = "folderName.v1"
    private let fileName = "便签.txt"

    private init() {
        folderName = defaults.string(forKey: nameKey)
    }

    var hasFolder: Bool {
        defaults.data(forKey: bookmarkKey) != nil
    }

    /// 记住用户选的文件夹。
    @discardableResult
    func adopt(_ url: URL) -> Bool {
        let started = url.startAccessingSecurityScopedResource()
        defer { if started { url.stopAccessingSecurityScopedResource() } }

        do {
            let data = try url.bookmarkData(
                options: .minimalBookmark,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            defaults.set(data, forKey: bookmarkKey)
            defaults.set(url.lastPathComponent, forKey: nameKey)
            folderName = url.lastPathComponent
            return true
        } catch {
            return false
        }
    }

    /// 直接写进已记住的文件夹。返回 false 时说明授权失效，需要重新选一次。
    @discardableResult
    func write(_ text: String) -> Bool {
        guard let bookmark = defaults.data(forKey: bookmarkKey) else { return false }

        var stale = false
        do {
            let url = try URL(
                resolvingBookmarkData: bookmark,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
            let started = url.startAccessingSecurityScopedResource()
            defer { if started { url.stopAccessingSecurityScopedResource() } }

            let target = url.appendingPathComponent(fileName)
            try text.write(to: target, atomically: true, encoding: .utf8)

            if stale,
               let fresh = try? url.bookmarkData(
                options: .minimalBookmark,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
               ) {
                defaults.set(fresh, forKey: bookmarkKey)
            }
            return true
        } catch {
            return false
        }
    }

    /// 切后台时的静默镜像，失败不打扰。
    func mirrorIfPossible(_ text: String) {
        guard hasFolder else { return }
        _ = write(text)
    }
}
