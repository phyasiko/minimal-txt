import SwiftUI
import UIKit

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

        // 任意位置长按：用系统原生 UIEditMenuInteraction 唤出自定义菜单，
        // 且不要求先选中文字——长按屏幕即可出「大爆炸」「存到文件夹」，编辑项另在下一级。
        let longPress = UILongPressGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleLongPress(_:))
        )
        longPress.minimumPressDuration = 0.35
        longPress.cancelsTouchesInView = false
        longPress.delegate = context.coordinator
        textView.addGestureRecognizer(longPress)

        let menuInteraction = UIEditMenuInteraction(delegate: context.coordinator)
        textView.addInteraction(menuInteraction)
        context.coordinator.editMenuInteraction = menuInteraction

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
                             UITextViewDelegate,
                             UIGestureRecognizerDelegate,
                             UIEditMenuInteractionDelegate {
        var parent: EditorView
        var lastScrollTopToken = 0
        var lastScrollBottomToken = 0
        var lastKnownText: String = ""
        weak var editMenuInteraction: UIEditMenuInteraction?

        /// 拉出历史的阻力阈值与半程触感临界点
        // UIScrollView 橡皮筋会压缩位移，90/45pt contentOffset 约等于手指拉 2.9/1.3cm
        private let pullThreshold: CGFloat = 90
        private let armThreshold: CGFloat = 45
        private var didArmHistoryFeedback = false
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
            didArmHistoryFeedback = false
            rigidFeedback.prepare()
        }

        /// 拉过半程给一次轻震，形成「有阻力、再使劲一点」的临界提示。
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            let store = parent.store
            guard !store.isShowingHistory, !store.previousText.isEmpty else { return }
            guard !didArmHistoryFeedback, overscroll(in: scrollView) >= armThreshold else { return }
            didArmHistoryFeedback = true
            haptic(.light)
        }

        /// 到顶后继续使劲下拉，拉出唯一一条历史页；干脆的 rigid 触感 + 弹簧回弹。
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            let store = parent.store
            guard !store.isShowingHistory, !store.previousText.isEmpty else { return }
            guard overscroll(in: scrollView) >= pullThreshold else {
                didArmHistoryFeedback = false
                return
            }
            didArmHistoryFeedback = false
            haptic(.rigid)
            withAnimation(EditorStyle.pageAnimation(reduceMotion: UIAccessibility.isReduceMotionEnabled)) {
                store.isShowingHistory = true
            }
        }

        // MARK: - 任意位置长按（不要求选中文字）

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // 滚动时手指在动我们不参与；长按拖动选字期间不弹键盘/不让滚动抢
            !(otherGestureRecognizer is UIPanGestureRecognizer && !isDragSelecting)
        }

        /// 让自定义长按优先于系统文本长按（系统那个只有命中文字才触发，还要求选字）。
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            false
        }

        /// 自定义长按是「按住 + 滑动」的组合手势，不能让滚动手势把它抢走
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            false
        }

        /// 长按：按住即选中落点下的词并弹菜单；不松手继续滑动则按原生手感扩选文字。
        /// 上一版长按后只落光标、不响应拖动，导致「按住 + 滑」完全选不了字。
        private var dragAnchor: UITextPosition?
        private var pressStartPoint: CGPoint = .zero
        private var isDragSelecting = false

        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            guard let textView = gesture.view as? UITextView else { return }
            let point = gesture.location(in: textView)

            switch gesture.state {
            case .began:
                isDragSelecting = false
                editMenuInteraction?.dismissMenu()
                textView.becomeFirstResponder()

                // 选中落点下的词（原生手感），记下拖动锚点
                pressStartPoint = point
                let position = textView.closestPosition(to: point) ?? textView.beginningOfDocument
                var anchor = position
                let word = textView.tokenizer.rangeEnclosingPosition(position, with: .word, inDirection: UITextDirection.storage(.forward))
                    ?? textView.tokenizer.rangeEnclosingPosition(position, with: .word, inDirection: UITextDirection.storage(.backward))
                if let word {
                    textView.selectedTextRange = word
                    anchor = word.start
                } else if let caret = textView.textRange(from: position, to: position) {
                    textView.selectedTextRange = caret
                }
                dragAnchor = anchor

                // 稍等片刻再弹菜单：期间若手指开始滑动拖选，就不弹，避免打断选字
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self, weak textView] in
                    guard let self, let textView, !self.isDragSelecting else { return }
                    let config = UIEditMenuConfiguration(identifier: nil, sourcePoint: point)
                    self.editMenuInteraction?.presentEditMenu(with: config)
                }

            case .changed:
                guard let anchor = dragAnchor else { return }
                // UILongPressGestureRecognizer 没有 translation，用起手点与当前点的位移
                let moved = abs(point.x - pressStartPoint.x) + abs(point.y - pressStartPoint.y)
                guard moved > 16 else { return }
                if !isDragSelecting {
                    isDragSelecting = true
                    editMenuInteraction?.dismissMenu()
                }
                let current = textView.closestPosition(to: point) ?? anchor
                // 用 offset(from:to:) 判断前后（UITextPosition 没有 compare）
                let forward = textView.offset(from: anchor, to: current) >= 0
                let range = forward
                    ? textView.textRange(from: anchor, to: current)
                    : textView.textRange(from: current, to: anchor)
                if let range {
                    textView.selectedTextRange = range
                }

            case .ended, .cancelled, .failed:
                if gesture.state == .ended, isDragSelecting,
                   let range = textView.selectedTextRange, !range.isEmpty {
                    // 拖选松手后重新弹出菜单，锚在选区上方
                    let rect = textView.firstRect(for: range)
                    let config = UIEditMenuConfiguration(
                        identifier: nil,
                        sourcePoint: CGPoint(x: rect.midX, y: max(rect.minY, 0))
                    )
                    editMenuInteraction?.presentEditMenu(with: config)
                }
                isDragSelecting = false
                dragAnchor = nil

            default:
                break
            }
        }

        func editMenuInteraction(
            _ interaction: UIEditMenuInteraction,
            menuFor configuration: UIEditMenuConfiguration,
            suggestedActions: [UIMenuElement]
        ) -> UIMenu? {
            _ = suggestedActions
            let selected = selectedText(in: interaction.view as? UITextView)
            return buildMenu(selected: selected)
        }

        func editMenuInteraction(
            _ interaction: UIEditMenuInteraction,
            targetRectFor configuration: UIEditMenuConfiguration
        ) -> CGRect {
            CGRect(origin: configuration.sourcePoint, size: CGSize(width: 1, height: 1))
        }

        func textView(
            _ textView: UITextView,
            editMenuForTextIn range: NSRange,
            suggestedActions: [UIMenuElement]
        ) -> UIMenu? {
            _ = suggestedActions
            let string = textView.text as NSString
            var selected = ""
            if range.location != NSNotFound,
               range.length > 0,
               range.location + range.length <= string.length {
                selected = string.substring(with: range)
            }
            return buildMenu(selected: selected)
        }

        private func selectedText(in textView: UITextView?) -> String {
            guard let textView,
                  let range = textView.selectedTextRange,
                  !range.isEmpty else { return "" }
            return textView.text(in: range) ?? ""
        }

        /// 一级菜单：系统标准编辑项 + 「更多」子菜单（右侧带展开箭头 ›），展开后是「大爆炸」「存到文件夹」。
        ///
        /// 按 Apple 原生编辑器（备忘录、信息）的规矩：
        /// - 文案用中文 iOS 编辑菜单的标准叫法（拷贝 / 剪切 / 粘贴 / 全选）；
        /// - 动作按当前状态禁用（无选区不能拷贝/剪切/全选，剪贴板无文本不能粘贴），灰掉而不是点了没反应；
        /// - 子菜单必须有非空标题，空标题会被当成内联分组，标题和 › 都不画（上一版就是这样变空的）；
        /// - 有意忽略 suggestedActions，去掉简⇄繁 / 自动填充 / 查询 / 翻译 / 搜索网页 / 学习 / 共享。
        private func buildMenu(selected: String) -> UIMenu {
            let textView = parent.store.textView
            let hasSelection = !(textView?.selectedTextRange?.isEmpty ?? true)
            let hasText = !(textView?.text ?? "").isEmpty
            let canPaste = UIPasteboard.general.hasStrings

            func standard(_ title: String, _ selector: String, enabled: Bool) -> UIAction {
                UIAction(title: title, attributes: enabled ? [] : .disabled) { [weak self] _ in
                    guard let textView = self?.parent.store.textView else { return }
                    UIApplication.shared.sendAction(Selector(selector), to: nil, from: textView, for: nil)
                    if selector == "copy:" || selector == "cut:" {
                        self?.parent.store.syncPasteboardChangeCount()
                    }
                }
            }

            // 文案用中文「拷贝」（中文 iOS 系统编辑菜单里的标准叫法，不是「复制」）。
            // 注意：不能用 String(localized: "Copy")——工程没有 Localizable.strings，
            // 查不到词条就会直接显示英文；系统菜单的中文是 UIKit 自己的本地化，不对外发光键。
            let basic: [UIMenuElement] = [
                standard("拷贝", "copy:", enabled: hasSelection),
                standard("剪切", "cut:", enabled: hasSelection),
                standard("粘贴", "paste:", enabled: canPaste),
                standard("全选", "selectAll:", enabled: hasText)
            ]
            let bang = UIAction(title: "大爆炸", image: UIImage(systemName: "sparkles")) { [weak self] _ in
                self?.parent.onBigBang(selected)
            }
            let folder = UIAction(title: "存到文件夹", image: UIImage(systemName: "folder")) { [weak self] _ in
                self?.parent.onSaveToFolder()
            }
            let extras = UIMenu(
                title: "更多",
                children: [bang, folder]
            )
            return UIMenu(children: basic + [extras])
        }
    }
}
