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
    /// 历史块文字颜色：按「下拉露出比例」由透明渐变到淡色（fade 0 = 完全不可见，1 = 完全露出）
    static func historyColor(fade: CGFloat) -> UIColor {
        let f = max(0, min(1, fade))
        return UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(white: 1, alpha: 0.58 * f)
                : UIColor(white: 0, alpha: 0.50 * f)
        }
    }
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
            // 只更新 inset；顶部安全区变化引起的位移补偿统一由 Coordinator.handleTextViewLayout 处理，
            // 避免这里和它各补一次（会多偏 44pt）
            contentInset = target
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
        // history 最新在前；按时间从旧到新排在正文上方，最新的历史紧贴当前正文
        let chronological = history.reversed()
        // 每条历史后面跟一个分隔；最后一条后面额外留出段落间距
        return spacer + chronological.map { $0 + EditorStyle.historySeparator }.joined()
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
        /// 历史块当前的显现程度（0 = 完全藏在上面不可见，1 = 完全露出）
        private var historyFade: CGFloat = 0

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

            // 重新灌入整段文本前先记下「是否正停在正文顶部」：
            // `textView.text = ...` 会把 contentOffset 重置到内容顶部（露出留白/历史），
            // 必须按原位置恢复，否则首页一进来或刚粘贴完就会看到历史。
            let oldBodyTop = bodyTopOffset(in: textView)
            let wasAtBodyTop = abs(textView.contentOffset.y - oldBodyTop) < 4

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
            if current != full, wasAtBodyTop || textView.bounds.height <= 1 {
                // 新内容/新粘贴：正文在顶部，历史藏回上方
                historyFade = 0
                applyHistoryAttributes(to: textView)
                updateHistoryBottomInset(for: textView)
                restAtBodyTop(textView, animated: false)
            } else {
                updateHistoryFade(for: textView)
                updateHistoryBottomInset(for: textView)
            }
        }

        /// 历史块：淡一档的颜色；正文：默认色
        private func applyHistoryAttributes(to textView: UITextView) {
            let prefixLength = lastKnownPrefixLength
            let total = textView.textStorage.length
            guard total > 0 else { return }
            let bodyRange = NSRange(location: min(prefixLength, total), length: max(0, total - prefixLength))
            applyHistoryColor(to: textView)
            if bodyRange.length > 0 {
                textView.textStorage.addAttribute(.foregroundColor,
                                                  value: UIColor.label,
                                                  range: bodyRange)
            }
        }

        /// 只改历史块颜色（下拉渐变时用）：不碰正文属性，避免长文每次滚动都重排整篇
        private func applyHistoryColor(to textView: UITextView) {
            let prefixLength = lastKnownPrefixLength
            let total = textView.textStorage.length
            guard prefixLength > 0, total > 0 else { return }
            textView.textStorage.addAttribute(.foregroundColor,
                                              value: EditorStyle.historyColor(fade: historyFade),
                                              range: NSRange(location: 0, length: min(prefixLength, total)))
        }

        /// 前缀（留白 + 历史）在文本容器里的排版高度。
        /// 用「行片段坐标」而不是 boundingRect：空行/换行 glyph 没有可视边界，
        /// boundingRect 可能不算它的高度；lineFragmentRect 的 minY/maxY 精确对应行位置。
        private func prefixLayoutHeight(in textView: UITextView) -> CGFloat {
            let total = textView.textStorage.length
            let length = min(lastKnownPrefixLength, total)
            guard length > 0 else { return 0 }
            let lm = textView.layoutManager
            if length < total {
                // 正文首字所在行的顶边 = 前缀全部排版高度
                let glyph = lm.glyphIndexForCharacter(at: length)
                return lm.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
            }
            // 正文为空（极少见）：取前缀最后一行底边作为正文行起点
            let glyph = lm.glyphIndexForCharacter(at: length - 1)
            return lm.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).maxY
        }

        /// 正文顶部对应的 contentOffset.y（正文首行落在安全区 + textContainerInset.top 处）
        private func bodyTopOffset(in textView: UITextView) -> CGFloat {
            guard lastKnownPrefixLength > 0 else { return -textView.adjustedContentInset.top }
            // 前缀首行本身位于 textContainerInset.top 处，偏移里不再重复加
            return prefixLayoutHeight(in: textView) - textView.adjustedContentInset.top
        }

        /// 历史块上方的「虚空」留白高度（12 行空行）：取历史首字所在行的顶边
        private func spacerHeight(in textView: UITextView) -> CGFloat {
            let historyStart = EditorStyle.historySpacerLines
            let total = textView.textStorage.length
            guard lastKnownPrefixLength > historyStart, total > historyStart else { return 0 }
            let glyph = textView.layoutManager.glyphIndexForCharacter(at: historyStart)
            return textView.layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
        }

        /// 历史块顶部（不含上方留白）对应的 contentOffset：停在这里 = 历史顶到屏幕最上面
        private func historyTopOffset(in textView: UITextView) -> CGFloat {
            spacerHeight(in: textView) - textView.adjustedContentInset.top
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

        /// 上次布局时的顶部安全区高度（状态栏/窗口变化时用来保持正文位置不跳）
        private var lastAdjustedTop: CGFloat = 0

        /// 布局（尺寸/安全区/键盘）变化后：重算底部余量，并在应该停在正文顶部时重新对齐
        func handleTextViewLayout(_ textView: UITextView) {
            let adjustedTop = textView.adjustedContentInset.top
            let topDelta = adjustedTop - lastAdjustedTop
            lastAdjustedTop = adjustedTop

            updateHistoryBottomInset(for: textView)

            if pendingRestAtBodyTop, textView.bounds.height > 1 {
                // 拿到真实尺寸 / 余量补好后：把正文对齐到顶部；
                // 只有「目标位置确实可达」才清掉 pending，避免布局还没稳定时被系统夹回去
                let target = bodyTopOffset(in: textView)
                let maxY = textView.contentSize.height + textView.adjustedContentInset.bottom - textView.bounds.height
                if maxY >= target - 0.5 {
                    if abs(textView.contentOffset.y - target) > 0.5 {
                        textView.setContentOffset(CGPoint(x: 0, y: target), animated: false)
                    }
                    pendingRestAtBodyTop = false
                    lastAdjustedTop = textView.adjustedContentInset.top
                }
                return
            }
            guard abs(topDelta) > 0.5,
                  !textView.isDragging, !textView.isTracking, !textView.isDecelerating else { return }

            // 顶部安全区变化（状态栏高度/横竖屏）：原来停在正文顶部就重新对齐，
            // 否则按差值平移，正文保持原位不跳；系统已夹到正确位置时不重复补偿
            let newBodyTop = bodyTopOffset(in: textView)
            let oldBodyTop = newBodyTop + topDelta
            let y = textView.contentOffset.y
            if abs(y - oldBodyTop) < 2 {
                restAtBodyTop(textView, animated: false)
            } else if abs(y - newBodyTop) < 2 {
                // 已经对齐，不动
            } else {
                textView.setContentOffset(CGPoint(x: 0, y: y - topDelta), animated: false)
            }
        }

        /// 仅在「首次布局前 bounds 为 0」时保持 pending，等拿到真实高度后再对齐一次
        private var pendingRestAtBodyTop = false

        /// 回到「正文满屏、历史藏在上面」的位置
        func restAtBodyTop(_ textView: UITextView, animated: Bool) {
            pendingHistoryTarget = nil
            didArmHistoryFeedback = false
            historyFade = -1
            updateHistoryFade(for: textView)
            updateHistoryBottomInset(for: textView)
            let y = bodyTopOffset(in: textView)
            textView.setContentOffset(CGPoint(x: 0, y: max(y, -textView.adjustedContentInset.top)), animated: animated)
            lastAdjustedTop = textView.adjustedContentInset.top
            // 首次布局（bounds 为 0）或余量还没补好时保持 pending，等布局回调里再对齐
            let maxY = textView.contentSize.height + textView.adjustedContentInset.bottom - textView.bounds.height
            pendingRestAtBodyTop = textView.bounds.height <= 1 || maxY < y - 0.5
        }

        /// 根据当前滚动位置更新历史块的显现度（0 = 完全不可见，1 = 历史顶到屏幕最上面）
        func updateHistoryFade(for textView: UITextView) {
            guard lastKnownPrefixLength > 0, !parent.store.history.isEmpty else {
                if historyFade != 0 {
                    historyFade = 0
                    applyHistoryColor(to: textView)
                }
                return
            }
            let top = bodyTopOffset(in: textView)
            let historyTop = historyTopOffset(in: textView)
            let span = max(1, top - historyTop)
            let shown = max(0, top - textView.contentOffset.y)
            let raw = min(1, shown / span)
            // 缓入缓出，避免刚拉一点就突然变深
            let eased = raw * raw * (3 - 2 * raw)
            // 量化到 0.02，避免每个滚动帧都重设 textStorage 属性
            let quantized = (eased * 50).rounded() / 50
            if abs(quantized - historyFade) > 0.001 {
                historyFade = quantized
                applyHistoryColor(to: textView)
            }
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

        /// scrollViewWillEndDragging 算出的吸附目标；没有惯性时由 didEndDragging 直接收过去
        private var pendingHistoryTarget: CGFloat?
        /// 本次拖拽是否从「正文顶部」起手：只有从收起态往下拉才触发「露出历史」的轻震
        private var dragStartedAtBodyTop = false

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            didArmHistoryFeedback = false
            pendingHistoryTarget = nil
            rigidFeedback.prepare()
            pendingRestAtBodyTop = false
            guard let textView = scrollView as? UITextView else { return }
            updateHistoryBottomInset(for: textView)
            dragStartedAtBodyTop = abs(scrollView.contentOffset.y - bodyTopOffset(in: textView)) < 4
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if let textView = scrollView as? UITextView {
                updateHistoryFade(for: textView)
            }
            // 只在手指从正文顶部往下拖时给轻震；减速/吸附动画经过时不重复震
            guard scrollView.isDragging, dragStartedAtBodyTop, !parent.store.history.isEmpty else { return }
            let shown = revealedHistory(in: scrollView)
            if !didArmHistoryFeedback, shown >= 60 {
                didArmHistoryFeedback = true
                haptic(.light)
            }
        }

        /// 松手时决定吸附目标：交给 UIScrollView 自己减速到 targetContentOffset，
        /// 不再用 UIView 动画改 offset（避免与系统惯性/减速互相打架）。
        /// 规则：
        /// - 从正文顶部往下拉（下拉出历史的主动作）：过阈值 → 停在历史顶部，否则弹回正文顶部；
        /// - 已经拉到历史区/正文区：作为一篇长文档自由滑动；只把「历史顶部上方的空白」兜回历史顶部，
        ///   以及不让正文区的惯性滑进历史区（历史只能靠下拉出现）。
        func scrollViewWillEndDragging(_ scrollView: UIScrollView,
                                       withVelocity velocity: CGPoint,
                                       targetContentOffset: UnsafeMutablePointer<CGPoint>) {
            guard let textView = scrollView as? UITextView,
                  !parent.store.history.isEmpty else { return }
            let top = bodyTopOffset(in: textView)
            let historyTop = historyTopOffset(in: textView)
            let y = scrollView.contentOffset.y

            if y < historyTop - 0.5 {
                // 拉进历史块上方的空白：兜回历史顶部（历史顶到屏幕最上面）
                pendingHistoryTarget = historyTop
                targetContentOffset.pointee = CGPoint(x: targetContentOffset.pointee.x, y: historyTop)
                if dragStartedAtBodyTop {
                    haptic(.rigid)
                }
                didArmHistoryFeedback = false
                return
            }

            if y < top - 0.5 {
                if dragStartedAtBodyTop {
                    // 主动下拉：按已露出的历史判断吸附
                    let historyHeight = max(1, top - historyTop)
                    // 阈值最高 200pt：历史很长时也能靠一次短拉展开，展开后可继续自由阅读
                    let threshold = min(historyHeight * 0.45, 200)
                    let shown = revealedHistory(in: scrollView)
                    let expanded = shown >= threshold
                    let target = expanded ? historyTop : top
                    pendingHistoryTarget = target
                    targetContentOffset.pointee = CGPoint(x: targetContentOffset.pointee.x, y: target)
                    if expanded {
                        haptic(.rigid)
                    }
                } else if targetContentOffset.pointee.y < historyTop {
                    // 普通滑动：惯性不冲进空白区
                    targetContentOffset.pointee.y = historyTop
                }
                didArmHistoryFeedback = false
                return
            }

            // 正文区：惯性若会滑进历史区，就把落点收在正文顶部（历史保持隐藏）
            if targetContentOffset.pointee.y < top {
                targetContentOffset.pointee.y = top
            }
            didArmHistoryFeedback = false
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            guard let textView = scrollView as? UITextView else { return }
            didArmHistoryFeedback = false
            if decelerate {
                // 惯性会落到 willEndDragging 的目标；保留 pending 供 didEndDecelerating 兜底校验
                return
            }
            if let target = pendingHistoryTarget {
                pendingHistoryTarget = nil
                animateOffset(textView, to: target, spring: true)
            } else {
                clampScrollToReadingRange(textView)
            }
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            guard let textView = scrollView as? UITextView else { return }
            if let target = pendingHistoryTarget {
                pendingHistoryTarget = nil
                if abs(textView.contentOffset.y - target) > 0.5 {
                    animateOffset(textView, to: target)
                }
            } else {
                clampScrollToReadingRange(textView)
            }
        }

        /// 兜底：只处理「历史顶部上方的空白」——不允许停在那里，收回到历史顶部。
        /// 历史区内部作为长文档允许自由停留；正文底部的回弹交给 UIScrollView。
        private func clampScrollToReadingRange(_ textView: UITextView) {
            guard !parent.store.history.isEmpty else { return }
            let historyTop = historyTopOffset(in: textView)
            if textView.contentOffset.y < historyTop - 0.5 {
                animateOffset(textView, to: historyTop)
            }
        }

        private func animateOffset(_ textView: UITextView, to y: CGFloat, spring: Bool = false) {
            let target = CGPoint(x: 0, y: y)
            let apply = { textView.setContentOffset(target, animated: false) }
            if UIAccessibility.isReduceMotionEnabled {
                UIView.animate(withDuration: 0.18, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: apply)
            } else if spring {
                UIView.animate(withDuration: 0.34, delay: 0, usingSpringWithDamping: 0.82,
                               initialSpringVelocity: 0.15,
                               options: [.allowUserInteraction, .beginFromCurrentState],
                               animations: apply, completion: nil)
            } else {
                UIView.animate(withDuration: 0.22, delay: 0, options: [.allowUserInteraction, .beginFromCurrentState], animations: apply)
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
