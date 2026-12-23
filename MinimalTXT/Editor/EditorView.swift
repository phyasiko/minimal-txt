import SwiftUI
import UIKit
import ObjectiveC

enum EditorStyle {
    static let fontSize: CGFloat = 17
    static let font: UIFont = .systemFont(ofSize: fontSize, weight: .regular)
    static let insetTop: CGFloat = 14
    static let insetLeft: CGFloat = 22
    static let insetBottom: CGFloat = 30
    static let insetRight: CGFloat = 22

    static let textInsets = UIEdgeInsets(top: insetTop, left: insetLeft, bottom: insetBottom, right: insetRight)

    /// 历史页切换：Apple 推荐的交互式收尾弹簧，欠阻尼轻过冲（约 3.8%），Q 弹而不晃
    static let pageSpring = Animation.interactiveSpring(response: 0.32, dampingFraction: 0.72, blendDuration: 0.20)

    /// 开启「减弱动态效果」时改用简短淡入淡出（Apple 无障碍准则：dissolve 替代 slide）
    static func pageAnimation(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.15) : pageSpring
    }
}

/// 正文/历史页的文字视图：铺满整屏（含状态栏与底部横条区域），
/// 用渐隐蒙版让文字在边缘「柔和淡出」，而不是被边界硬切成半行；
/// 安全区改为手动计入 contentInset，保证首行仍在状态栏下方、末行在底部横条上方。
///
/// 为什么不用系统的 `UIScrollEdgeEffect`：iOS 26 的滚动边缘效果只在
/// 「有固定栏（导航栏/Tab 栏）压住滚动内容」时才会渲染（Apple 文档描述为
/// pinned controls 与滚动内容之间的过渡）。本 App 是无栏的纯文字页，
/// 实测只会得到边界硬切，所以改用确定性更高的渐隐蒙版，观感对齐系统 soft 边缘。
final class SoftEdgeTextView: UITextView {
    private let fadeLayer = CAGradientLayer()

    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        configureFadeLayer()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureFadeLayer()
    }

    private func configureFadeLayer() {
        fadeLayer.colors = [
            UIColor.clear.cgColor,
            UIColor.black.cgColor,
            UIColor.black.cgColor,
            UIColor.clear.cgColor
        ]
        fadeLayer.startPoint = CGPoint(x: 0.5, y: 0)
        fadeLayer.endPoint = CGPoint(x: 0.5, y: 1)
        layer.mask = fadeLayer
    }

    /// 设备安全区（窗口级），兼容 SwiftUI 托管视图里 safeAreaInsets 为 0 的情况
    private var deviceInsets: UIEdgeInsets {
        let windowTop = window?.safeAreaInsets.top ?? 0
        let windowBottom = window?.safeAreaInsets.bottom ?? 0
        return UIEdgeInsets(
            top: max(windowTop, safeAreaInsets.top),
            left: 0,
            bottom: max(windowBottom, safeAreaInsets.bottom),
            right: 0
        )
    }

    override func layoutSubviews() {
        let insets = deviceInsets
        let old = contentInset
        if abs(old.top - insets.top) > 0.5 || abs(old.bottom - insets.bottom) > 0.5 {
            // 手动改 contentInset 不会自动挪 contentOffset：原本停在顶部就把偏移一起对齐，
            // 否则首行会被顶进状态栏里（看起来像丢字）
            let wasAtTop = contentOffset.y <= -old.top + 1
            contentInset = insets
            if wasAtTop { contentOffset.y = -insets.top }
        }
        super.layoutSubviews()
        updateFadeLayer()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    /// 滚动会改 bounds.origin；用 bounds 当蒙版 frame 抵消位移，把渐隐区钉在可视边缘
    override var contentOffset: CGPoint {
        didSet {
            if oldValue != contentOffset { updateFadeLayer() }
        }
    }

    /// 渐隐蒙版：
    /// - 顶部：状态栏区域（insets.top 起 14pt 内）逐步透明，文字「淡入」到正文；
    /// - 正文区：完全不透明，文字清晰；
    /// - 底部：安全区（底部横条）上方 18pt 起逐步透明，文字「淡出」到横条。
    /// 用 bounds 当蒙版 frame，滚动时随之移动，等效于把渐隐区钉在可视边缘。
    private func updateFadeLayer() {
        let size = bounds.size
        guard size.height > 1 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fadeLayer.frame = bounds
        let insets = deviceInsets
        let safe = max(insets.top, 1)
        let topEnd = min((safe + 14) / size.height, 0.45)
        let bottomStart = max((size.height - max(insets.bottom, 0) - 18) / size.height, 0.55)
        fadeLayer.locations = [0, NSNumber(value: topEnd), NSNumber(value: bottomStart), 1]
        CATransaction.commit()
    }
}

struct EditorView: UIViewRepresentable {
    @ObservedObject var store: NoteStore
    let onBigBang: (String) -> Void
    let onSaveToFolder: () -> Void
    let onCopyAll: () -> Void
    /// 交互式下拉：首页可被拉下的位移（0（首页）~ 屏幕高度（历史页））
    let onPullChange: (CGFloat) -> Void
    /// 松手结算：位移 + 速度（pt/s，向下为正）
    let onPullEnd: (CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = SoftEdgeTextView()
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.textColor = .label
        textView.tintColor = UIColor(named: "AccentColor") ?? UIColor.systemBlue
        textView.font = EditorStyle.font
        textView.text = store.text
        context.coordinator.lastKnownText = store.text

        textView.isEditable = true
        textView.isSelectable = true
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
        textView.showsVerticalScrollIndicator = false
        // 安全区由 SoftEdgeTextView 手动计入 contentInset（首行落在状态栏下方、末行在横条上方），
        // 不再让 UIKit 自动调整，避免与铺满整屏的布局叠加出错
        textView.contentInsetAdjustmentBehavior = .never

        // 代码友好：关掉系统会“改掉你写的字”的那些开关
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.smartInsertDeleteType = .no
        textView.spellCheckingType = .no
        textView.autocorrectionType = .no
        textView.autocapitalizationType = .none
        textView.keyboardDismissMode = .interactive

        textView.textContainerInset = EditorStyle.textInsets
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainer.widthTracksTextView = true

        // 系统的滚动边缘效果要有固定栏（导航栏/Tab 栏）压住内容才会渲染，本页没有栏，
        // 这里明确关掉它，改由 SoftEdgeTextView 的渐隐蒙版做上下边缘的柔和过渡。
        if #available(iOS 26.0, *) {
            textView.topEdgeEffect.isHidden = true
            textView.bottomEdgeEffect.isHidden = true
        }

        // 不注册自定义长按：任意位置长按会把光标跳到末尾，用户明确取消。
        // 选字与菜单全部交回系统（原生「拷贝/剪切/粘贴/全选」），
        // 我们只通过 UITextViewDelegate 的 editMenuForTextIn 追加「更多」子菜单。
        textView.inputAccessoryView = context.coordinator.makeAccessoryBar()

        store.textView = textView
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self

        // 只有外部改动了正文（收录剪贴板 / 导入 / 大爆炸插入）才回灌，
        // 否则每敲一个字都会重设 text、丢光标位置。
        if context.coordinator.lastKnownText != store.text, textView.text != store.text {
            let selection = textView.selectedRange
            textView.text = store.text
            let length = (store.text as NSString).length
            let location = min(selection.location, length)
            let selLength = min(selection.length, length - location)
            textView.selectedRange = NSRange(location: location, length: selLength)
            context.coordinator.lastKnownText = store.text
        }

        if context.coordinator.lastScrollTopToken != store.scrollTopToken {
            context.coordinator.lastScrollTopToken = store.scrollTopToken
            // 顶部停在 contentInset 之上，不是 0（0 会把首行顶进状态栏）
            let topOffset = CGPoint(x: 0, y: -textView.adjustedContentInset.top)
            textView.setContentOffset(topOffset, animated: false)
        }
        if context.coordinator.lastScrollBottomToken != store.scrollBottomToken {
            context.coordinator.lastScrollBottomToken = store.scrollBottomToken
            let end = (textView.text as NSString).length
            textView.scrollRangeToVisible(NSRange(location: end, length: 0))
        }
    }

    final class Coordinator: NSObject,
                             UITextViewDelegate {
        var parent: EditorView
        var lastScrollTopToken = 0
        var lastScrollBottomToken = 0
        var lastKnownText: String = ""
        /// 本次下拉是否已由手势那侧给过 rigid 震动（RootView 据此去重，避免一次切换震两下）
        var didFireHistoryHaptic = false
        /// 交互式下拉：首页被拉下时把位移实时报给外层（下面历史页跟着露出来）
        private var pullStartOverscroll: CGFloat?
        /// 拉到一半时的轻震（提示可以松手落到历史页）
        private var didArmPullFeedback = false
        private let lightFeedback = UIImpactFeedbackGenerator(style: .light)
        /// HIG：rigid 是「刚性元素卡入位」的干脆碰撞，比 medium 更利落、又不过重
        private let rigidFeedback = UIImpactFeedbackGenerator(style: .rigid)

        init(_ parent: EditorView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            lastKnownText = textView.text
            parent.store.text = textView.text
        }

        private func overscroll(in scrollView: UIScrollView) -> CGFloat {
            -scrollView.adjustedContentInset.top - scrollView.contentOffset.y
        }

        private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
            let generator = style == .light ? lightFeedback : rigidFeedback
            generator.prepare()
            generator.impactOccurred()
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            guard !parent.store.isShowingHistory, !parent.store.previousText.isEmpty else { return }
            pullStartOverscroll = nil
            didArmPullFeedback = false
            rigidFeedback.prepare()
        }

        /// 交互式下拉：首页被往下拉时，把「要露出的高度」实时报给外层，
        /// 下面的历史页跟着被露出来（实时预览）；拉过一半给一次轻震。
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            let store = parent.store
            guard !store.isShowingHistory, !store.previousText.isEmpty else { return }

            let over = overscroll(in: scrollView)
            if pullStartOverscroll == nil, over > 0 { pullStartOverscroll = over }

            // 橡皮筋会压缩位移：按「当前过冲 - 起始过冲」放大 3 倍换算成手指位移，
            // 这样拉一段就能看到历史页，而不是拉到手指发酸才露出一点。
            let base = pullStartOverscroll ?? 0
            let pull = max(0, over - base) * 3
            parent.onPullChange(pull)

            if !didArmPullFeedback, pull >= (UIScreen.main.bounds.height * 0.2) {
                didArmPullFeedback = true
                haptic(.light)
            }
        }

        /// 松手结算：把「位移 + 速度」交给外层决定落历史页还是弹回。
        /// 速度用 scrollView 的 pan 手势速度（向下为正），与系统 sheet 的 dismiss 判定一致。
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            let store = parent.store
            guard !store.isShowingHistory, !store.previousText.isEmpty else { return }

            let over = overscroll(in: scrollView)
            let base = pullStartOverscroll ?? 0
            let pull = max(0, over - base) * 3
            let velocity = scrollView.panGestureRecognizer.velocity(in: scrollView).y

            pullStartOverscroll = nil
            didArmPullFeedback = false

            // 松手后总是要「结算」：拉得不够就弹回首页（外层动画走弹簧），
            // 拉够了就吸附到历史页。橡皮筋回弹不会走 didEndDecelerating，所以在这里一次决断。
            parent.onPullEnd(pull, velocity)
        }

        // MARK: - 键盘上方工具栏（三个胶囊，与系统键盘同款材质）

        func makeAccessoryBar() -> UIView {
            let bar = UIInputView(
                frame: CGRect(x: 0, y: 0, width: 0, height: 56),
                inputViewStyle: .keyboard
            )
            bar.autoresizingMask = [.flexibleWidth]
            bar.allowsSelfSizing = true

            // 工具栏内容交给 SwiftUI：胶囊用系统材质（ultraThinMaterial / glassEffect），
            // 外观与键盘同族，深浅色自动适配
            let actions = KeyboardBarActions(
                copy: { [weak self] in self?.parent.onCopyAll() },
                bigBang: { [weak self] in self?.parent.onBigBang("") },
                save: { [weak self] in self?.parent.onSaveToFolder() }
            )
            let host = UIHostingController(rootView: KeyboardBarView(actions: actions))
            host.view.backgroundColor = .clear
            host.view.translatesAutoresizingMaskIntoConstraints = false
            bar.addSubview(host.view)
            NSLayoutConstraint.activate([
                host.view.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
                host.view.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
                host.view.topAnchor.constraint(equalTo: bar.topAnchor),
                host.view.bottomAnchor.constraint(equalTo: bar.bottomAnchor)
            ])
            objc_setAssociatedObject(bar, &self.hostKey, host, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return bar
        }

        /// 用实例属性做关联 key 的地址：Swift 不允许对 `static var` 做 `&`（inout），
        /// 之前写成 `&Coordinator.hostKey` 会编译报错。
        private var hostKey: UInt8 = 0

        // MARK: - 菜单（系统原生 + 「更多」子菜单）

        /// 系统编辑菜单的扩展入口：只把「更多」塞进 suggestedActions 之后，
        /// 基础项（拷贝/剪切/粘贴/全选）和系统行为完全原生。
        func textView(
            _ textView: UITextView,
            editMenuForTextIn range: NSRange,
            suggestedActions: [UIMenuElement]
        ) -> UIMenu? {
            _ = range
            let bang = UIAction(title: "大爆炸", image: UIImage(systemName: "sparkles")) { [weak self] _ in
                self?.parent.onBigBang("")
            }
            let folder = UIAction(title: "存到文件夹", image: UIImage(systemName: "folder")) { [weak self] _ in
                self?.parent.onSaveToFolder()
            }
            let extras = UIMenu(title: "更多", children: [bang, folder])
            return UIMenu(children: suggestedActions + [extras])
        }

    }
}
