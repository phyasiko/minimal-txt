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

    /// 下拉拉出历史页的转场：从下方顶入，与手势方向一致；减弱动态效果时淡入淡出
    static func pageTransition(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .asymmetric(
            insertion: .move(edge: .bottom).combined(with: .opacity),
            removal: .move(edge: .top).combined(with: .opacity)
        )
    }
}

/// Apple HIG《状态栏》：模糊状态栏底下的内容，保证时间与信号可读，
/// 让滚动的文字从毛玻璃下朦胧滑过，而不是被硬切或与状态栏重叠。
/// UIVisualEffectView 的 alpha 不能小于 1，故常驻、不调透明度。
struct TopBlurBar: View {
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                // SwiftUI 没有 frame(maxWidth:height:) 重载，必须用 min/max 成对参数或单独 frame(height:)
                StatusBarBlurView()
                    .frame(minWidth: 0, maxWidth: .infinity)
                    .frame(height: geo.safeAreaInsets.top)
                Color.primary.opacity(0.06)
                    .frame(maxWidth: .infinity)
                    .frame(height: 0.5)
            }
            .allowsHitTesting(false)
        }
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
    }
}

private struct StatusBarBlurView: UIViewRepresentable {
    func makeUIView(context: Context) -> UIVisualEffectView {
        let view = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {}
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
        // 顶部：UIKit 自动把安全区计入内容内边距，正文停在状态栏下方；
        // 滚动穿过顶部时由 RootView 的 TopBlurBar 提供模糊过渡。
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

        // 任意位置长按：命中文字时交给系统原生长按（保留选字和拖拽手柄），
        // 空白区域由本手势补位，用官方 UIEditMenuInteraction 唤出同一套菜单。
        let longPress = UILongPressGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleLongPress(_:))
        )
        longPress.minimumPressDuration = 0.40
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

        // MARK: - 任意位置长按

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        @objc func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
            guard gesture.state == .began, let textView = gesture.view as? UITextView else { return }
            let point = gesture.location(in: textView)
            // 有字符可长按的区域交给系统原生处理，保留选字与拖拽手柄
            if textView.characterRange(at: point) != nil { return }
            // 空白区域：光标落到落点并唤出同一套自定义菜单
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

        /// 一级菜单：拷贝 / 剪切 / 粘贴 / 全选 + 展开箭头；
        /// 展开后仅有「大爆炸」「存到文件夹」，不重复基础编辑项。
        /// 有意忽略 suggestedActions，移除简⇄繁 / 自动填充 / 查询 / 翻译 / 搜索网页 / 学习 / 共享。
        private func buildMenu(selected: String) -> UIMenu {
            // 基础编辑走 UIResponderStandardEditActions 标准选择器，由响应链派发。
            func standard(_ title: String, _ selector: String) -> UIAction {
                UIAction(title: title) { [weak self] _ in
                    guard let textView = self?.parent.store.textView else { return }
                    UIApplication.shared.sendAction(Selector(selector), to: nil, from: textView, for: nil)
                    if selector == "copy:" || selector == "cut:" {
                        self?.parent.store.syncPasteboardChangeCount()
                    }
                }
            }
            let basic: [UIMenuElement] = [
                standard("拷贝", "copy:"),
                standard("剪切", "cut:"),
                standard("粘贴", "paste:"),
                standard("全选", "selectAll:")
            ]
            let bang = UIAction(title: "大爆炸", image: UIImage(systemName: "sparkles")) { [weak self] _ in
                self?.parent.onBigBang(selected)
            }
            let folder = UIAction(title: "存到文件夹", image: UIImage(systemName: "folder")) { [weak self] _ in
                self?.parent.onSaveToFolder()
            }
            let extras = UIMenu(title: "", children: [bang, folder])
            return UIMenu(children: basic + [extras])
        }
    }
}
