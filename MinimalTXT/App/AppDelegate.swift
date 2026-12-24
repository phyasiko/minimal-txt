import UIKit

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

    /// Apple 官方在 `applicationDidEnterBackground(_:)` 返回之后才拍 App 切换器快照，
    /// 因此必须在此返回前完成场景 UI 清理。SwiftUI `scenePhase` 的通知晚于该时机，
    /// 在那里 dismiss 会被延后到回前台，导致重开 App 时弹窗闪现一下才消失。
    func applicationDidEnterBackground(_ application: UIApplication) {
        BigBangSheetController.dismissActiveForBackground()
    }
}
