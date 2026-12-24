import SwiftUI
import UIKit

struct RootView: View {
    /// 空态矢量标记（替代原占位文案）的额外上边距：落在状态栏下方，与正文首行齐平。
    private let safeTopPadding: CGFloat = 54

    // 品牌名统一在 Brand.displayName，改一处即可。

    @ObservedObject var store: NoteStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var inbox = ImportInbox.shared

    /// 大爆炸弹窗（系统原生 sheet）已 present 时持有它，防止重复弹出
    @State private var bangController: BigBangSheetController?

    /// 键盘是否可见：驱动按钮在「大爆炸」与「收起键盘」两态之间切换。
    /// 按钮的上下位置交给 SwiftUI 自带的键盘安全区避让（overlay 贴底，键盘升起时自动抬到键盘上方），
    /// 不再叠加手算的 keyboardInset，否则会被抬高两次（v3.1 build 17 修正）。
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
                PenTouchPaperMark()
                    .padding(.leading, EditorStyle.insetLeft)
                    .padding(.top, EditorStyle.insetTop + safeTopPadding)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottomTrailing) {
            if bangController == nil {
                bangButton
                    // 键盘升起时由系统键盘安全区把整个 overlay 抬到键盘上方，
                    // 这里只留按钮与「底部安全区 / 键盘顶边」之间 18pt 的呼吸距离。
                    .padding(.trailing, bangButtonMargin)
                    .padding(.bottom, bangButtonMargin)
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
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                store.captureClipboardIfNeeded()
                store.consumePendingImport()
            case .inactive:
                store.commitComposition()
            case .background:
                store.flush()
                // 主关闭入口在 AppDelegate.applicationDidEnterBackground(_:)（早于系统拍切换器快照）；
                // 这里只做幂等兜底，正常路径下 bangController 已由同步 onDismissed 清空。
                if let controller = bangController {
                    bangController = nil
                    controller.dismissForAppBackground()
                }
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
        .modifier(KeyboardVisibilityObserver(visible: $keyboardVisible))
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
    /// 跟手拖动、惯性、速度吸附、系统弹簧、圆角与背景变暗都由系统实现（不显示 grabber）。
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

// MARK: - 首页空态矢量标记

/// 「在纸张上要落笔」的纯矢量图形：一支钢笔笔尖悬在纸面基线上方，正对落笔点。
/// 全部由 SwiftUI `Path` 绘制，颜色用系统语义色 `.tertiaryLabel`（深浅外观自适应），
/// 不使用任何文字、SF Symbol 或自写 RGB；只在首页全文为空时显示，一有文字立即消失。
private struct PenTouchPaperMark: View {
    private static let ink = Color(.tertiaryLabel)

    var body: some View {
        ZStack {
            Path { p in
                // 笔尖（尖端正对纸面落笔点，尚未触纸）
                let tip = CGPoint(x: 27, y: 34)
                let leftWing = CGPoint(x: 20.6, y: 19.2)
                let rightWing = CGPoint(x: 12.2, y: 27.6)
                let shoulder = CGPoint(x: 14.3, y: 21.3)
                let leftTail = CGPoint(x: 13.5, y: 12.1)
                let rightTail = CGPoint(x: 5.1, y: 20.5)

                p.move(to: leftTail)
                p.addLine(to: leftWing)
                p.addCurve(to: rightWing, control1: shoulder, control2: shoulder)
                p.addLine(to: rightTail)

                p.move(to: leftWing)
                p.addLine(to: tip)
                p.addLine(to: rightWing)

                // 笔尖中缝
                p.move(to: CGPoint(x: 24.9, y: 31.9))
                p.addLine(to: CGPoint(x: 15.7, y: 22.7))

                // 纸面基线
                p.move(to: CGPoint(x: 4, y: 38))
                p.addLine(to: CGPoint(x: 40, y: 38))
            }
            .stroke(Self.ink, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))

            // 落笔点
            Path { p in
                p.addEllipse(in: CGRect(x: 25.7, y: 36.7, width: 2.6, height: 2.6))
            }
            .fill(Self.ink)
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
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

// MARK: - 键盘可见性

/// 监听系统键盘的 frame 变化，只维护「键盘是否可见」这一个状态（切按钮图标用）；
/// 按钮本身的上移由 SwiftUI 的键盘安全区避让完成，避免与手算 inset 双重上移。
private struct KeyboardVisibilityObserver: ViewModifier {
    @Binding var visible: Bool

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                guard let window = keyWindow(),
                      let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
                else { return }
                let inWindow = window.convert(frame, from: nil)
                let overlap = max(window.bounds.maxY - inWindow.minY, 0)
                let shown = overlap > 1
                if shown != visible {
                    visible = shown
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                if visible {
                    visible = false
                }
            }
    }

    private func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
    }
}
