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
        textView.contentInsetAdjustmentBehavior = .scrollEdge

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

        if context.coordinator.lastScrollToken != store.scrollToken {
            context.coordinator.lastScrollToken = store.scrollToken
            let end = (textView.text as NSString).length
            textView.scrollRangeToVisible(NSRange(location: end, length: 0))
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: EditorView
        var lastScrollToken = 0
        var lastKnownText: String = ""

        init(_ parent: EditorView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            lastKnownText = textView.text
            parent.store.text = textView.text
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

            let bang = UIAction(title: "大爆炸", image: UIImage(systemName: "sparkles")) { [weak self] _ in
                self?.parent.onBigBang(selected)
            }
            let folder = UIAction(title: "存到文件夹", image: UIImage(systemName: "folder")) { [weak self] _ in
                self?.parent.onSaveToFolder()
            }

            var actions: [UIMenuElement] = suggestedActions
            actions.append(bang)
            actions.append(folder)
            return UIMenu(children: actions)
        }
    }
}
