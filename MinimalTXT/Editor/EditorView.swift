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

struct EditorView: UIViewRepresentable {
    @ObservedObject var store: NoteStore
    let onBigBang: (String) -> Void
    let onSaveToFolder: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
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
        // 让 UIKit 把安全区计入内容内边距，正文首行落在状态栏下方
        textView.contentInsetAdjustmentBehavior = .always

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

        // 状态栏边缘：用 iOS 26 的系统滚动边缘效果（soft = 文字从状态栏下方柔和淡出），
        // 不再自建任何遮罩。用户设备是 iOS 26，不需要为旧系统兜底。
        if #available(iOS 26.0, *) {
            textView.topEdgeEffect.style = .soft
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
            textView.setContentOffset(.zero, animated: false)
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
            true
        }

        /// 让自定义长按优先于系统文本长按（系统那个只有命中文字才触发，还要求选字）。
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            false
        }

        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began, let textView = gesture.view as? UITextView else { return }
            let point = gesture.location(in: textView)

            // 光标落到落点（不选字也能定位），长按屏幕即可呼出菜单
            if let position = textView.closestPosition(to: point),
               let range = textView.textRange(from: position, to: position) {
                textView.selectedTextRange = range
            }
            textView.becomeFirstResponder()

            let config = UIEditMenuConfiguration(identifier: nil, sourcePoint: point)
            editMenuInteraction?.presentEditMenu(with: config)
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
