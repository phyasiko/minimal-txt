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
        // 顶部：让 UIKit 自动把安全区计入内容内边距，正文会停在状态栏下方，
        // 滚动时从系统自带的模糊边缘滑过——我们不额外画遮罩。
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

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: EditorView
        var lastScrollTopToken = 0
        var lastScrollBottomToken = 0
        var lastKnownText: String = ""

        /// 拉出历史的阻力阈值与半程触感临界点
        // UIScrollView 橡皮筋会压缩位移，90/45pt contentOffset 约等于手指拉 2.9/1.3cm
        private let pullThreshold: CGFloat = 90
        private let armThreshold: CGFloat = 45
        private var didArmHistoryFeedback = false
        private let lightFeedback = UIImpactFeedbackGenerator(style: .light)
        private let mediumFeedback = UIImpactFeedbackGenerator(style: .medium)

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
            let generator = style == .light ? lightFeedback : mediumFeedback
            generator.prepare()
            generator.impactOccurred()
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            didArmHistoryFeedback = false
            mediumFeedback.prepare()
        }

        /// 拉过半程给一次轻震，形成「有阻力、再使劲一点」的触感提示。
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            let store = parent.store
            guard !store.isShowingHistory, !store.previousText.isEmpty else { return }
            guard !didArmHistoryFeedback, overscroll(in: scrollView) >= armThreshold else { return }
            didArmHistoryFeedback = true
            haptic(.light)
        }

        /// 到顶后继续使劲下拉，拉出唯一一条历史页；中震 + 弹簧回弹。
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            let store = parent.store
            guard !store.isShowingHistory, !store.previousText.isEmpty else { return }
            guard overscroll(in: scrollView) >= pullThreshold else {
                didArmHistoryFeedback = false
                return
            }
            didArmHistoryFeedback = false
            haptic(.medium)
            withAnimation(EditorStyle.pageAnimation(reduceMotion: UIAccessibility.isReduceMotionEnabled)) {
                store.isShowingHistory = true
            }
        }

        func textView(
            _ textView: UITextView,
            editMenuForTextIn range: NSRange,
            suggestedActions: [UIMenuElement]
        ) -> UIMenu? {
            let string = textView.text as NSString
            var selected = ""
            if range.location != NSNotFound,
               range.length > 0,
               range.location + range.length <= string.length {
                selected = string.substring(with: range)
            }

            // 自建极简菜单：有意忽略 suggestedActions，彻底移除简⇄繁 / 自动填充 /
            // 查询 / 翻译 / 搜索网页 / 学习 / 共享等系统智能项。
            _ = suggestedActions
            // 基础编辑走 UIResponderStandardEditActions 的标准选择器，由响应链派发。
            func standard(_ title: String, _ selector: String) -> UIAction {
                UIAction(title: title) { [weak self] _ in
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
            let extras: [UIMenuElement] = [bang, folder]
            return UIMenu(children: basic + extras)
        }
    }
}
