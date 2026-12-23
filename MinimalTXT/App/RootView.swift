import SwiftUI
import UIKit

struct RootView: View {
    /// 占位文案的额外上边距：让「粘贴进来…」落在状态栏下方，与正文首行齐平。
    private let safeTopPadding: CGFloat = 54

    // 品牌名统一在 Brand.displayName，改一处即可。

    @ObservedObject var store: NoteStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var inbox = ImportInbox.shared

    /// 大爆炸弹窗（系统原生 sheet）已 present 时持有它，防止重复弹出
    @State private var bangController: BigBangSheetController?

    /// 键盘顶边距屏幕底部的距离（0 = 键盘未弹出）：用于让右下角大爆炸按钮跟随键盘上移。
    @State private var keyboardInset: CGFloat = 0
    /// 键盘是否可见：驱动按钮在「大爆炸」与「收起键盘」两态之间切换。
    @State private var keyboardVisible = false

    /// 悬浮大爆炸按钮的直径与边距（HIG：触控目标不小于 44×44pt）
    private let bangButtonSize: CGFloat = 54
    private let bangButtonMargin: CGFloat = 18

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(.systemBackground)
                .ignoresSafeArea()

            EditorView(
                store: store,
                onBigBang: { selection in openBigBang(selection) }
            )
            // 铺满整屏（状态栏/底部横条之下），靠 SoftEdgeTextView 的渐隐蒙版柔和收边
            .ignoresSafeArea(.container, edges: [.top, .bottom])

            if store.text.isEmpty {
                Text("粘贴进来，或者直接开始写")
                    .font(.system(size: EditorStyle.fontSize))
                    .foregroundStyle(Color(.tertiaryLabel))
                    .padding(.leading, EditorStyle.insetLeft)
                    .padding(.top, EditorStyle.insetTop + safeTopPadding)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottomTrailing) {
            if bangController == nil {
                bangButton
                    // 键盘弹出时按钮跟着抬到键盘上方；键盘收起时贴回底部安全区上方。
                    .padding(.trailing, bangButtonMargin)
                    .padding(.bottom, bangButtonMargin + keyboardInset)
                    .transition(reduceMotion ? AnyTransition.opacity : .scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toast {
                ToastView(message: toast.message)
                    .padding(.bottom, 20)
                    .transition(
                        reduceMotion
                            ? AnyTransition.opacity
                            : AnyTransition.move(edge: .bottom)
                                .combined(with: .opacity)
                                .combined(with: .scale(scale: 0.94, anchor: .bottom))
                    )
            }
        }
        .animation(reduceMotion ? Animation.easeInOut(duration: 0.20) : .easeOut(duration: 0.22), value: store.toast)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: keyboardInset)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                store.captureClipboardIfNeeded()
                store.consumePendingImport()
            case .inactive:
                store.commitComposition()
            case .background:
                store.flush()
            @unknown default:
                break
            }
        }
        .onChange(of: inbox.url) { _, _ in
            store.consumePendingImport()
        }
        .onAppear {
            store.captureClipboardIfNeeded()
        }
        .modifier(KeyboardInsetObserver(inset: $keyboardInset, visible: $keyboardVisible))
    }

    /// 右下角圆形悬浮按钮（跟随键盘上移）：
    /// - 键盘收起（首页无键盘）：显示「大爆炸」图标，点击打开大爆炸；
    /// - 键盘升起：逐渐切换成「收起键盘」的向下图标，点击让键盘消失。
    private var bangButton: some View {
        let keyboardShown = keyboardVisible
        return Button {
            if keyboardShown {
                store.textView?.resignFirstResponder()
            } else {
                openBigBang("")
            }
        } label: {
            ZStack {
                Image(systemName: "sparkles")
                    .opacity(keyboardShown ? 0 : 1)
                    .scaleEffect(keyboardShown ? 0.6 : 1)
                    .rotationEffect(.degrees(keyboardShown ? -25 : 0))
                Image(systemName: "keyboard.chevron.compact.down")
                    .opacity(keyboardShown ? 1 : 0)
                    .scaleEffect(keyboardShown ? 1 : 0.6)
            }
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(.primary)
            .frame(width: bangButtonSize, height: bangButtonSize)
            .animation(reduceMotion ? .easeInOut(duration: 0.15) : .easeInOut(duration: 0.22), value: keyboardShown)
        }
        .modifier(BangButtonSurface())
        .accessibilityLabel(keyboardShown ? "收起键盘" : "大爆炸")
    }

    // MARK: - 大爆炸

    /// 大爆炸永远炸「当前页全文」（用户要求：不承接选中的一段）。
    /// 参数保留但忽略，只为兼容菜单调用的签名。
    private func openBigBang(_ selection: String) {
        _ = selection
        guard bangController == nil else { return }
        // 打开前取消选区并收起键盘：页面干净（不留蓝色高亮），键盘也不会盖住面板
        if let tv = store.textView {
            let caret = tv.selectedRange.location
            tv.resignFirstResponder()
            tv.selectedRange = NSRange(location: caret, length: 0)
        }
        let clipped = String(store.text.prefix(1500))
        let chips = BigBang.explode(clipped)
        guard !chips.isEmpty else { return }
        presentBigBang(chips: chips)
    }

    /// 用系统原生 sheet（`UISheetPresentationController`）弹出大爆炸：
    /// 跟手拖动、惯性、吸附、圆角、grabber、背景缩放变暗都由系统实现。
    private func presentBigBang(chips: [BangChip]) {
        guard bangController == nil, let host = topViewController() else { return }
        let controller = BigBangSheetController(chips: chips)
        // RootView 是 struct，不能 [weak self]：直接捕获 store（类）；控制器用 weak 防循环
        controller.onCopyDone = { value in
            store.copyToPasteboard(value)
        }
        controller.onKeyboardLock = { locked in
            store.isKeyboardLocked = locked
        }
        controller.onDismissed = { [weak controller] in
            guard let controller else { return }
            if bangController === controller { bangController = nil }
        }
        bangController = controller
        host.present(controller, animated: true)
    }

    /// 当前最上层的可 present 控制器
    private func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        guard let root = window?.rootViewController else { return nil }
        var top = root
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}

// MARK: - 悬浮按钮外观

/// 圆形大爆炸按钮外观：iOS 26 用系统 `glassEffect` 圆形玻璃材质；
/// 更低版本退回系统材质 `ultraThinMaterial` + 细描边 + 阴影，明暗模式自动适配。
private struct BangButtonSurface: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(Circle())
        } else {
            content
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.06), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.14), radius: 12, x: 0, y: 5)
                .contentShape(Circle())
        }
    }
}

// MARK: - 键盘跟随

/// 监听系统键盘的 frame 变化，把「键盘顶边距屏幕底部」的高度写入绑定：
/// 键盘弹出时按钮随之上移，收起时回到原位。
private struct KeyboardInsetObserver: ViewModifier {
    @Binding var inset: CGFloat
    @Binding var visible: Bool

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                update(with: note)
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                inset = 0
                visible = false
            }
    }

    private func update(with note: Notification) {
        guard let window = keyWindow(),
              let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        else { return }
        // 键盘 frame 是屏幕坐标：顶边在窗口高度之外（或正好在底边）即视为收起。
        // SwiftUI 的 bottom 对齐 overlay 本来就在底部安全区上方，所以按钮只需再抬高
        // 「键盘插入高度 - 底部安全区高度」，正好贴到键盘顶边上方。
        let keyboardHeight = frame.origin.y >= window.bounds.height
            ? 0
            : max(window.bounds.height - frame.origin.y, 0)
        let value = max(keyboardHeight - window.safeAreaInsets.bottom, 0)
        if abs(value - inset) > 0.5 {
            inset = value
        }
        let shown = value > 1
        if shown != visible {
            visible = shown
        }
    }

    private func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
    }
}
