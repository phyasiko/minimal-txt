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

    /// 历史记录与正文之间的分隔（空行）
    static let historySeparator = "\n\n"
    /// 历史块上方的「虚空」留白（空行数）：历史完全拉出后继续下拉，会露出这段空白，像从上方虚无里拉出来
    static let historySpacerLines = 12
    /// 历史块文字颜色：比正文淡一档，一眼能分出「这是历史」
    static let historyColor: UIColor = {
        UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(white: 1, alpha: 0.55)
                : UIColor(white: 0, alpha: 0.45)
        }
    }()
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

    /// 额外底部滚动余量：短文本时也让「正文顶到屏幕、历史藏在上面」这个位置可达
    /// （否则 UIScrollView 会把 contentOffset 夹回顶部，历史就露出来了）。
    var extraBottomInset: CGFloat = 0

    /// 布局完成回调（内容尺寸/安全区变化后，由外部重算底部余量与静止位置）
    var onLayout: (() -> Void)?

    override func layoutSubviews() {
        let insets = deviceInsets
        let old = contentInset
        let target = UIEdgeInsets(top: insets.top, left: 0, bottom: insets.bottom + extraBottomInset, right: 0)
        if abs(old.top - target.top) > 0.5 || abs(old.bottom - target.bottom) > 0.5 {
            let wasAtTop = contentOffset.y <= -old.top + 1
            contentInset = target
            if wasAtTop { contentOffset.y = -target.top }
        }
        super.layoutSubviews()
        updateFadeLayer()
        onLayout?()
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

    /// 历史块（排在正文前面的只读前缀）+ 正文，同一个 UITextView 里：
    /// 往外滑（手指往下拉）就把上面的历史顶出来，像一份很长的文档里上面几段被藏在首页上方。
    static func historyPrefix(_ history: [String]) -> String {
        guard !history.isEmpty else { return "" }
        // 上方先放一段「虚空」空白（空行），下拉时先拉出空白再拉出历史
        let spacer = String(repeating: "\n", count: EditorStyle.historySpacerLines)
        // 每条历史后面跟一个分隔；最后一条后面额外留出段落间距
        return spacer + history.map { $0 + EditorStyle.historySeparator }.joined()
    }

    static func fullText(history: [String], body: String) -> String {
        historyPrefix(history) + body
    }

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

        textView.onLayout = { [weak coordinator = context.coordinator, weak textView] in
            guard let coordinator, let textView else { return }
            coordinator.handleTextViewLayout(textView)
        }

        store.textView = textView
        context.coordinator.sync(to: textView, force: true)
        context.coordinator.restAtBodyTop(textView, animated: false)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.sync(to: textView, force: false)

        if context.coordinator.lastScrollTopToken != store.scrollTopToken {
            context.coordinator.lastScrollTopToken = store.scrollTopToken
            context.coordinator.restAtBodyTop(textView, animated: false)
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
        /// 上次同步时的正文（不含历史块）
        var lastKnownBody: String = ""
        /// 上次同步时的历史
        var lastKnownHistory: [String] = []
        /// 外层传给编辑器的额外属性：目前不用
        var lastKnownPrefixLength: Int = 0

        private let lightFeedback = UIImpactFeedbackGenerator(style: .light)
        private let rigidFeedback = UIImpactFeedbackGenerator(style: .rigid)
        private var didArmHistoryFeedback = false

        init(_ parent: EditorView) {
            self.parent = parent
        }

        // MARK: - 同步文本（历史块 + 正文）

        /// 把 store 的 (history, text) 同步进 textView：前缀只读，正文可编辑。
        func sync(to textView: UITextView, force: Bool) {
            let history = parent.store.history
            let body = parent.store.text
            let historyChanged = history != lastKnownHistory
            let bodyChanged = lastKnownBody != body
            guard force || historyChanged || bodyChanged else { return }

            let full = EditorView.fullText(history: history, body: body)
            let prefixLength = (EditorView.historyPrefix(history) as NSString).length
            let current = textView.text ?? ""

            if current != full {
                let selected = textView.selectedRange
                // 保留正文中的光标位置：按「相对正文」的偏移换算
                let bodyOffset = max(0, selected.location - lastKnownPrefixLength)
                let bodySelection = max(0, min(selected.length, (full as NSString).length - prefixLength))
                textView.text = full
                let newLoc = min(prefixLength + bodyOffset, (full as NSString).length)
                let newLen = min(bodySelection, (full as NSString).length - newLoc)
                textView.selectedRange = NSRange(location: newLoc, length: newLen)
            }
            lastKnownBody = body
            lastKnownHistory = history
            lastKnownPrefixLength = prefixLength
            applyHistoryAttributes(to: textView)
            updateHistoryBottomInset(for: textView)
        }

        /// 历史块：淡一档的颜色；正文：默认色
        private func applyHistoryAttributes(to textView: UITextView) {
            let prefixLength = lastKnownPrefixLength
            let total = textView.textStorage.length
            guard total > 0 else { return }
            let bodyRange = NSRange(location: min(prefixLength, total), length: max(0, total - prefixLength))
            if prefixLength > 0 {
                textView.textStorage.addAttribute(.foregroundColor,
                                                  value: EditorStyle.historyColor,
                                                  range: NSRange(location: 0, length: prefixLength))
            }
            if bodyRange.length > 0 {
                textView.textStorage.addAttribute(.foregroundColor,
                                                  value: UIColor.label,
                                                  range: bodyRange)
            }
        }

        /// 正文顶部对应的 contentOffset.y：历史块高度（含其末尾间距）
        private func bodyTopOffset(in textView: UITextView) -> CGFloat {
            let prefixLength = lastKnownPrefixLength
            guard prefixLength > 0 else { return -textView.adjustedContentInset.top }
            let range = NSRange(location: 0, length: min(prefixLength, textView.textStorage.length))
            let glyphRange = textView.layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let rect = textView.layoutManager.boundingRect(forGlyphRange: glyphRange, in: textView.textContainer)
            return rect.height + textView.textContainerInset.top - textView.adjustedContentInset.top
        }

        /// 历史块上方的「虚空」留白高度（空行排版高度）
        private func spacerHeight(in textView: UITextView) -> CGFloat {
            let count = min(EditorStyle.historySpacerLines, textView.textStorage.length)
            guard count > 0 else { return 0 }
            let range = NSRange(location: 0, length: count)
            let glyphRange = textView.layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            return textView.layoutManager.boundingRect(forGlyphRange: glyphRange, in: textView.textContainer).height
        }

        /// 历史块顶部（不含上方留白）对应的 contentOffset：停在这里 = 历史顶到屏幕最上面
        private func historyTopOffset(in textView: UITextView) -> CGFloat {
            spacerHeight(in: textView) + textView.textContainerInset.top - textView.adjustedContentInset.top
        }

        /// 正文可见高度（扣掉安全区；不含为隐藏历史而补的底部余量）
        private func visibleHeight(in textView: UITextView) -> CGFloat {
            let extra = (textView as? SoftEdgeTextView)?.extraBottomInset ?? 0
            let baseBottom = textView.adjustedContentInset.bottom - extra
            return max(1, textView.bounds.height - textView.adjustedContentInset.top - baseBottom)
        }

        /// 正文（不含历史前缀）的高度（含底部文字内边距）
        private func bodyHeight(in textView: UITextView) -> CGFloat {
            let total = textView.textStorage.length
            let loc = min(lastKnownPrefixLength, total)
            let length = total - loc
            guard length > 0 else { return 0 }
            let range = NSRange(location: loc, length: length)
            let glyphRange = textView.layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let rect = textView.layoutManager.boundingRect(forGlyphRange: glyphRange, in: textView.textContainer)
            return rect.height + textView.textContainerInset.bottom
        }

        /// 阅读区允许滚到的最大坐标（正文底对齐屏幕底；再往下是底部留白）
        private func maxReadingOffset(in textView: UITextView) -> CGFloat {
            let top = bodyTopOffset(in: textView)
            let visible = visibleHeight(in: textView)
            let body = bodyHeight(in: textView)
            return top + max(0, body - visible)
        }

        /// 短文本时补一段底部滚动余量，让「正文满屏、历史完全藏在上方」成立
        func updateHistoryBottomInset(for textView: UITextView) {
            guard let tv = textView as? SoftEdgeTextView else { return }
            let prefixLength = lastKnownPrefixLength
            if prefixLength == 0 {
                if tv.extraBottomInset != 0 { tv.extraBottomInset = 0 }
                return
            }
            textView.layoutManager.ensureLayout(for: textView.textContainer)
            let used = textView.layoutManager.usedRect(for: textView.textContainer).height
            let contentHeight = used + textView.textContainerInset.top + textView.textContainerInset.bottom
            let baseBottom = tv.contentInset.bottom - tv.extraBottomInset
            let required = bodyTopOffset(in: textView) + textView.bounds.height - contentHeight
            let extra = max(0, required - baseBottom)
            if abs(extra - tv.extraBottomInset) > 0.5 {
                tv.extraBottomInset = extra
                tv.contentInset = UIEdgeInsets(top: tv.contentInset.top, left: 0, bottom: baseBottom + extra, right: 0)
            }
        }

        /// 布局（尺寸/安全区/键盘）变化后：重算底部余量，并在应该停在正文顶部时重新对齐
        func handleTextViewLayout(_ textView: UITextView) {
            updateHistoryBottomInset(for: textView)
            if pendingRestAtBodyTop {
                restAtBodyTop(textView, animated: false)
            }
        }

        /// 记住「下次布局要回到正文顶部」（短文本首次布局前 bounds 为 0，余量算不准）
        private var pendingRestAtBodyTop = false

        /// 回到「正文满屏、历史藏在上面」的位置
        func restAtBodyTop(_ textView: UITextView, animated: Bool) {
            pendingRestAtBodyTop = true
            updateHistoryBottomInset(for: textView)
            let y = bodyTopOffset(in: textView)
            textView.setContentOffset(CGPoint(x: 0, y: max(y, -textView.adjustedContentInset.top)), animated: animated)
        }

        // MARK: - 输入（历史块只读）

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            // 任何触碰历史块的编辑都拒绝
            if range.location < lastKnownPrefixLength { return false }
            return true
        }

        func textViewDidChange(_ textView: UITextView) {
            let full = textView.text ?? ""
            let ns = full as NSString
            let start = min(lastKnownPrefixLength, ns.length)
            lastKnownBody = ns.substring(from: start)
            parent.store.text = lastKnownBody
            // 注意：不在输入过程中重套 textStorage 属性——那会打断中文输入法的组合态
            // （marked text 被重置）。历史块颜色只在「历史内容变化」时由 sync 统一刷新。
            updateHistoryBottomInset(for: textView)
        }

        // MARK: - 下拉出历史：历史块排在正文上方，往下拉（内容往下走）就把它顶出来

        /// 已经往下拉出多少历史（pt）：0 = 正文满屏、历史全藏着；
        /// 正数 = 历史块从上面露出了多少。
        private func revealedHistory(in scrollView: UIScrollView) -> CGFloat {
            guard let textView = scrollView as? UITextView else { return 0 }
            return max(0, bodyTopOffset(in: textView) - scrollView.contentOffset.y)
        }

        private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
            let generator = style == .light ? lightFeedback : rigidFeedback
            generator.prepare()
            generator.impactOccurred()
        }

        private var dragStartedAtBodyTop = true

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            didArmHistoryFeedback = false
            rigidFeedback.prepare()
            pendingRestAtBodyTop = false
            guard let textView = scrollView as? UITextView else { return }
            updateHistoryBottomInset(for: textView)
            // 只有在正文顶部附近起手，才允许「下拉出历史」
            dragStartedAtBodyTop = abs(scrollView.contentOffset.y - bodyTopOffset(in: textView)) < 4
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard !parent.store.history.isEmpty, dragStartedAtBodyTop else { return }
            let shown = revealedHistory(in: scrollView)
            // 拉过一小段给一次轻震（提示「可以松手了」）
            if !didArmHistoryFeedback, shown >= 60 {
                didArmHistoryFeedback = true
                haptic(.light)
            }
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            guard let textView = scrollView as? UITextView else { return }
            didArmHistoryFeedback = false
            if !parent.store.history.isEmpty, dragStartedAtBodyTop {
                let shown = revealedHistory(in: scrollView)
                let historyHeight = max(1, bodyTopOffset(in: textView) - historyTopOffset(in: textView))
                let expanded = shown >= historyHeight * 0.45
                if expanded {
                    haptic(.rigid)
                }
                // 松手吸附：拉过 ~45% → 停在历史顶部（历史顶到屏幕最上面）；否则弹回正文顶部
                let target = expanded ? historyTopOffset(in: textView) : bodyTopOffset(in: textView)
                springScroll(textView, to: target)
                return
            }
            clampScrollToReadingRange(textView)
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            guard let textView = scrollView as? UITextView else { return }
            clampScrollToReadingRange(textView)
        }

        /// 松手后的吸附/回弹：用 UIKit 弹簧动画（与系统下拉手感一致），并尊重「减弱动态效果」
        private func springScroll(_ textView: UITextView, to y: CGFloat) {
            let target = CGPoint(x: 0, y: y)
            if UIAccessibility.isReduceMotionEnabled {
                UIView.animate(withDuration: 0.20, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                    textView.setContentOffset(target, animated: false)
                }
            } else {
                UIView.animate(withDuration: 0.42, delay: 0, usingSpringWithDamping: 0.74,
                               initialSpringVelocity: 0.3,
                               options: [.allowUserInteraction, .beginFromCurrentState]) {
                    textView.setContentOffset(target, animated: false)
                }
            }
        }

        /// 把滚动位置收回阅读范围：
        /// - 超过正文底部（底部留白）→ 弹回正文底部；
        /// - 历史区域里：已拉过历史顶部 → 收在历史顶部（展开态）；只拉出一小段 → 弹回正文顶部。
        private func clampScrollToReadingRange(_ textView: UITextView) {
            let top = bodyTopOffset(in: textView)
            let maxY = max(top, maxReadingOffset(in: textView))
            let y = textView.contentOffset.y

            if y > maxY + 0.5 {
                animateOffset(textView, to: maxY)
                return
            }
            guard y < top - 0.5 else { return }

            if !parent.store.history.isEmpty {
                let historyTop = historyTopOffset(in: textView)
                if y <= historyTop + 0.5 {
                    if abs(y - historyTop) > 0.5 {
                        animateOffset(textView, to: historyTop)
                    }
                    return
                }
            }
            animateOffset(textView, to: top)
        }

        private func animateOffset(_ textView: UITextView, to y: CGFloat) {
            UIView.animate(withDuration: 0.22, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
                textView.setContentOffset(CGPoint(x: 0, y: y), animated: false)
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
