import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// 由 RootView 注册；进后台时与弹窗关闭在同一同步入口立即落盘，
    /// 避免 SwiftUI `scenePhase` 晚于系统拍切换器快照而丢掉防抖窗口内的最后输入。
    static weak var activeStore: NoteStore?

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

    /// Apple 官方在 `applicationDidEnterBackground(_:)` 返回之后才拍 App 切换器快照，
    /// 因此必须在此返回前完成场景 UI 清理与文本落盘。SwiftUI `scenePhase` 的通知晚于该时机：
    /// 在那里 dismiss 会被延后到回前台导致弹窗闪现，flush 也会让防抖窗口内的最后输入有丢失风险。
    func applicationDidEnterBackground(_ application: UIApplication) {
        BigBangSheetController.dismissActiveForBackground()
        Self.activeStore?.flush()
    }
}
