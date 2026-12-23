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
}

/// 正文文字视图：铺满整屏（含状态栏与底部横条区域），
/// 用渐隐蒙版让文字在边缘「柔和淡出」，而不是被边界硬切成半行；
/// 安全区改为手动计入 contentInset，保证首行仍在状态栏下方、末行在底部横条上方。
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
        let target = UIEdgeInsets(top: insets.top, left: 0, bottom: insets.bottom, right: 0)
        if abs(old.top - target.top) > 0.5 || abs(old.bottom - target.bottom) > 0.5 {
            let wasAtTop = contentOffset.y <= -old.top + 1
            contentInset = target
            if wasAtTop { contentOffset.y = -target.top }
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

    override var contentOffset: CGPoint {
        didSet {
            if oldValue != contentOffset { updateFadeLayer() }
        }
    }

    /// 渐隐蒙版：顶部状态栏区域与底部横条上方各留一段渐隐，中间完全清晰。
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

        textView.isEditable = true
        textView.isSelectable = true
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
        textView.showsVerticalScrollIndicator = false
        textView.contentInsetAdjustmentBehavior = .never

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

        if #available(iOS 26.0, *) {
            textView.topEdgeEffect.isHidden = true
            textView.bottomEdgeEffect.isHidden = true
        }

        textView.inputAccessoryView = context.coordinator.makeAccessoryBar()

        store.textView = textView
        context.coordinator.sync(to: textView, force: true)
        context.coordinator.applyKeyboardLock(to: textView, locked: store.isKeyboardLocked)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.sync(to: textView, force: false)
        context.coordinator.applyKeyboardLock(to: textView, locked: store.isKeyboardLocked)

        if context.coordinator.lastScrollTopToken != store.scrollTopToken {
            context.coordinator.lastScrollTopToken = store.scrollTopToken
            textView.setContentOffset(CGPoint(x: 0, y: -textView.adjustedContentInset.top), animated: false)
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
        /// 上一次与 textView 对齐的文本；自己输入时不回灌，避免打断中文输入法组合态
        private var lastSyncedText: String = ""
        /// 上一次应用的键盘锁状态：弹窗打开期间锁住正文（不可编辑/不可选），关闭后恢复
        private var lastKeyboardLocked: Bool = false

        init(_ parent: EditorView) {
            self.parent = parent
        }

        // MARK: - 同步文本（外部整页替换才灌入）

        func sync(to textView: UITextView, force: Bool) {
            let text = parent.store.text
            guard force || lastSyncedText != text else { return }
            lastSyncedText = text
            if textView.text != text {
                textView.text = text
                textView.selectedRange = NSRange(location: 0, length: 0)
            }
            textView.typingAttributes = [
                .font: EditorStyle.font,
                .foregroundColor: UIColor.label
            ]
        }

        func textViewDidChange(_ textView: UITextView) {
            let current = textView.text ?? ""
            lastSyncedText = current
            parent.store.text = current
        }

        /// 防御：锁定期间即使系统尝试让正文进入编辑或改文本，也一律拒绝。
        func textViewShouldBeginEditing(_ textView: UITextView) -> Bool {
            !parent.store.isKeyboardLocked
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            !parent.store.isKeyboardLocked
        }

        /// 大爆炸弹窗期间：正文是非编辑、非可选状态且不担任第一响应者，点到也不会呼出键盘；
        /// 弹窗关闭后恢复可编辑、可选字，并在用户重新点正文时正常输入。
        func applyKeyboardLock(to textView: UITextView, locked: Bool) {
            guard locked != lastKeyboardLocked else { return }
            lastKeyboardLocked = locked
            if locked {
                if textView.isFirstResponder {
                    textView.resignFirstResponder()
                }
                textView.isEditable = false
                textView.isSelectable = false
            } else {
                textView.isEditable = true
                textView.isSelectable = true
            }
        }

        // MARK: - 键盘上方工具栏（三个胶囊，与系统键盘同款材质）

        func makeAccessoryBar() -> UIView {
            let bar = UIInputView(
                frame: CGRect(x: 0, y: 0, width: 0, height: 56),
                inputViewStyle: .keyboard
            )
            bar.autoresizingMask = [.flexibleWidth]
            bar.allowsSelfSizing = true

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

        private var hostKey: UInt8 = 0
    }
}
