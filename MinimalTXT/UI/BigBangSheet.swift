import SwiftUI
import UIKit

/// 大爆炸底部面板。
///
/// 不用系统 `.sheet`：系统 sheet 在内容任意位置上下拖动都会升降/下滑，选词时极易误触。
/// 这里只让顶部「横条」响应拖动：上拉展开、下拉收起、拉过阈值关闭；
/// 内容区只负责滚动和点选词块，拖它不会移动面板。
struct BigBangOverlay: View {
    let payload: BangPayload
    let onAction: (BangAction) -> Void
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: Set<Int> = []
    @State private var isExpanded = false
    /// 面板拖动只在松手时结算（detent 语义）；拖动期间只改 offset，不动布局。
    @State private var dragTranslation: CGFloat = 0
    @State private var scrollOffset: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    @State private var indicatorVisible = false
    @State private var hideIndicatorTask: Task<Void, Never>?

    private var selectedText: String {
        payload.chips
            .filter { picked.contains($0.id) }
            .map(\.text)
            .joined()
    }

    var body: some View {
        GeometryReader { proxy in
            let screenHeight = proxy.size.height
            let insets = proxy.safeAreaInsets
            let fallbackBottom: CGFloat = insets.bottom > 0 ? insets.bottom : 34
            let mediumHeight = screenHeight * 0.52
            let largeHeight = screenHeight * 0.90
            let restHeight = isExpanded ? largeHeight : mediumHeight

            ZStack(alignment: .bottom) {
                Color.black
                    .opacity(0.22 * (1 - min(max(dragTranslation, 0) / 400, 0.7)))
                    .contentShape(Rectangle())
                    .onTapGesture { onClose() }

                panel(bottomInset: fallbackBottom)
                    .frame(maxWidth: .infinity)
                    .frame(height: restHeight, alignment: .top)
                    .background(
                        .ultraThinMaterial,
                        in: UnevenRoundedRectangle(
                            topLeadingRadius: 34,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: 34,
                            style: .continuous
                        )
                    )
                    .clipShape(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 34,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: 34,
                            style: .continuous
                        )
                    )
                    .offset(y: dragTranslation)
            }
        }
        .ignoresSafeArea()
        .onDisappear {
            hideIndicatorTask?.cancel()
        }
    }

    // MARK: - 面板

    private func panel(bottomInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            grabber
            header
            chipBoard(bottomInset: bottomInset)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .clipped()
    }

    /// 顶部横条：整块面板**唯一**可拖动的位置。
    /// 规格对齐系统 sheet 的 grabber：36×5pt 圆角胶囊、次级标签色，触摸热区 44pt 高。
    /// 符合 HIG：可缩放面板必须提供 grabber，且点一下它在 detent 之间切换、
    /// 拖它跟手缩放，VoiceOver 也能操作。
    private var grabber: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color(.tertiaryLabel).opacity(0.55))
                .frame(width: 36, height: 5)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("调整高度")
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isExpanded ? "已展开" : "半屏")
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    dragTranslation = value.translation.height
                }
                .onEnded { value in
                    let drag = value.translation.height
                    let predicted = value.predictedEndTranslation.height
                    let animation: Animation = reduceMotion
                        ? .easeInOut(duration: 0.15)
                        : .spring(response: 0.38, dampingFraction: 0.86)

                    // 一次点按（几乎没位移）：按 HIG 在 detents 之间切换，不关闭
                    if abs(drag) < 6 && abs(predicted) < 6 {
                        withAnimation(animation) {
                            isExpanded.toggle()
                            dragTranslation = 0
                        }
                        return
                    }

                    if isExpanded {
                        if drag > 220 || predicted > 420 {
                            withAnimation(animation) { dragTranslation = 0 }
                            onClose()
                        } else {
                            withAnimation(animation) {
                                if drag > 60 { isExpanded = false }
                                dragTranslation = 0
                            }
                        }
                    } else {
                        if drag > 140 || predicted > 300 {
                            withAnimation(animation) { dragTranslation = 0 }
                            onClose()
                        } else {
                            withAnimation(animation) {
                                if drag < -60 || predicted < -140 { isExpanded = true }
                                dragTranslation = 0
                            }
                        }
                    }
                }
        )
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("大爆炸")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)

            Spacer()

            Button {
                onAction(.copy(selectedText))
                onClose()
            } label: {
                Text("复制")
                    .font(.system(size: 15, weight: .medium))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
            }
            .disabled(picked.isEmpty)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: picked.count)
        }
        .padding(.horizontal, 22)
        .padding(.top, 6)
        .padding(.bottom, 12)
    }

    /// 词块区：用一个原生 UIScrollView + FlowLayout 承载词块，
    /// 自己实现「点按/划动逐词选中」，不再让系统滚动手势抢走横向划选。
    private func chipBoard(bottomInset: CGFloat) -> some View {
        ChipBoardViewRepresentable(
            chips: payload.chips,
            picked: picked,
            bottomInset: bottomInset,
            onToggle: { id in
                if picked.contains(id) {
                    picked.remove(id)
                } else {
                    picked.insert(id)
                }
            },
            onScroll: { offset, height in
                handleBoardScroll(offset: offset, height: height)
            }
        )
        .overlay(alignment: .topTrailing) {
            GeometryReader { viewport in
                thinScrollIndicator(viewportHeight: viewport.size.height)
            }
        }
    }

    private func handleBoardScroll(offset: CGFloat, height: CGFloat) {
        if abs(offset - scrollOffset) > 0.5 {
            scrollOffset = offset
            flashIndicator()
        }
        if abs(height - contentHeight) > 0.5 {
            contentHeight = height
        }
    }

    /// 自绘细滚动条：比系统滚动条更细（3pt）、更短，滚动时才浮现，静止 0.6s 后淡出。
    @ViewBuilder
    private func thinScrollIndicator(viewportHeight: CGFloat) -> some View {
        let scrollable = contentHeight > viewportHeight + 1
        let track = max(viewportHeight - 8, 1)
        let thumbHeight = scrollable ? max(26, track * viewportHeight / max(contentHeight, 1)) : 0
        let travel = max(track - thumbHeight, 1)
        let progress = scrollable
            ? min(max(scrollOffset / max(contentHeight - viewportHeight, 1), 0), 1)
            : 0

        if scrollable {
            Capsule()
                .fill(Color(.tertiaryLabel).opacity(0.5))
                .frame(width: 3, height: thumbHeight)
                .offset(y: 4 + progress * travel)
                .padding(.trailing, 4)
                .opacity(indicatorVisible ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: indicatorVisible)
                .allowsHitTesting(false)
        }
    }

    private func flashIndicator() {
        indicatorVisible = true
        hideIndicatorTask?.cancel()
        hideIndicatorTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            indicatorVisible = false
        }
    }
}

// MARK: - 词区块（UIScrollView 承载，点按/划动逐词选中）

/// 词块的「大爆炸」区域：
/// - 垂直滚动：`UIScrollView.panGestureRecognizer`；
/// - 选中：自己加一个 `UIPanGestureRecognizer`（`minimumNumberOfTouches = maximumNumberOfTouches = 1`），
///   位移取「起点 + translation」，水平位移超过 6pt 才进入划选，按下点直接命中词、划到哪选到哪；
/// - 两个手势并发、互不抢：由 `gestureRecognizerShouldBegin` 按位移方向分工——横向划 = 选词，纵向划 = 滚动。
///
/// 为什么不用 SwiftUI `ScrollView + onTapGesture`：SwiftUI 的 `onTapGesture` 与
/// 系统滚动共存时，一旦手指有位移就会被 `UIScrollView` 的 pan 判为滚动，点击取消、
/// 横向划也变成滚动（用户反馈「只能单点，点着滑变成滚动」）。
final class ChipBoardView: UIView, UIGestureRecognizerDelegate {
    private let scrollView = UIScrollView()
    private let contentView = UIView()

    private var chips: [BangChip] = []
    private var picked: Set<Int> = []
    private var bottomInset: CGFloat = 0

    private var chipViews: [Int: UILabel] = [:]
    private var chipFrames: [Int: CGRect] = [:]
    private var layoutWidth: CGFloat = 0
    private var lastLayoutBottomInset: CGFloat = -1

    private var anchorID: Int?
    /// 是否已经进入「划选」态（一旦进入就不再当点按处理）
    private var didToggleAnchor = false
    private weak var selectGesture: UIPanGestureRecognizer?

    var onToggle: ((Int) -> Void)?
    var onScroll: ((CGFloat, CGFloat) -> Void)?

    private static let chipFont = UIFont.systemFont(ofSize: 15)
    private static let horizontalPadding: CGFloat = 22
    private static let spacing: CGFloat = 6
    private static let lineSpacing: CGFloat = 7
    private static let chipMinHeight: CGFloat = 44

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = .clear
        clipsToBounds = true

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.backgroundColor = .clear
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = true
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = self
        addSubview(scrollView)

        contentView.backgroundColor = .clear
        contentView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentView)

        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])

        // 纵向滚动：系统 pan；横向划选交给 select 手势（见 gestureRecognizerShouldBegin）

        // 选中：按下就定位到词，划动距离超过阈值后扩选，松手时按「最后一个划到的词」结算
        let select = UIPanGestureRecognizer(target: self, action: #selector(handleSelect(_:)))
        select.minimumNumberOfTouches = 1
        select.maximumNumberOfTouches = 1
        select.delegate = self
        scrollView.addGestureRecognizer(select)
        selectGesture = select
    }

    // MARK: - 数据

    func configure(chips: [BangChip], picked: Set<Int>, bottomInset: CGFloat) {
        let chipsChanged = chips.map(\.id) != self.chips.map(\.id)
        let insetChanged = abs(bottomInset - self.bottomInset) > 0.5
        self.chips = chips
        self.picked = picked
        self.bottomInset = bottomInset

        if chipsChanged {
            rebuildChipViews()
        }
        applyPickedStyles()
        if insetChanged {
            setNeedsLayout()
        }
    }

    private func rebuildChipViews() {
        chipViews.values.forEach { $0.removeFromSuperview() }
        chipViews.removeAll()
        chipFrames.removeAll()

        for chip in chips {
            let label = UILabel()
            label.text = chip.text
            label.font = Self.chipFont
            label.textAlignment = .center
            label.layer.cornerRadius = 9
            label.layer.cornerCurve = .continuous
            label.clipsToBounds = true
            label.isUserInteractionEnabled = false
            contentView.addSubview(label)
            chipViews[chip.id] = label
        }
        setNeedsLayout()
    }

    private func applyPickedStyles() {
        for chip in chips {
            applyStyle(chip)
        }
    }

    private func applyStyle(_ chip: BangChip) {
        guard let label = chipViews[chip.id] else { return }
        let on = picked.contains(chip.id)
        label.textColor = on ? .white : (chip.isPunctuation ? .secondaryLabel : .label)
        label.backgroundColor = on
            ? UIColor.tintColor
            : (chip.isPunctuation ? .clear : .secondarySystemFill)
    }

    // MARK: - 布局（FlowLayout）

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        guard width > 1 else { return }
        let heightChanged = abs(lastLayoutBottomInset - bottomInset) > 0.5
        guard abs(width - layoutWidth) > 0.5 || chipFrames.isEmpty || heightChanged else { return }
        layoutWidth = width
        lastLayoutBottomInset = bottomInset

        var x = Self.horizontalPadding
        var y: CGFloat = 2
        var rowHeight: CGFloat = 0
        var frames: [Int: CGRect] = [:]

        for chip in chips {
            let label = chipViews[chip.id]
            let textWidth = (chip.text as NSString).size(withAttributes: [.font: Self.chipFont]).width
            let horizontal: CGFloat = chip.isPunctuation ? 5 : 10
            let w = ceil(textWidth) + horizontal * 2
            let available = width - Self.horizontalPadding

            if x > Self.horizontalPadding, x + w > available {
                x = Self.horizontalPadding
                y += rowHeight + Self.lineSpacing
                rowHeight = 0
            }
            let frame = CGRect(x: x, y: y, width: min(w, available), height: Self.chipMinHeight)
            frames[chip.id] = frame
            label?.frame = frame
            x += frame.width + Self.spacing
            rowHeight = max(rowHeight, frame.height)
        }
        chipFrames = frames
        if rowHeight > 0 {
            y += rowHeight
        }
        let contentHeight = y + bottomInset + 20
        let target = CGSize(width: width, height: max(contentHeight, 0))
        if scrollView.contentSize != target {
            scrollView.contentSize = target
        }
    }

    // MARK: - 手势

    @objc private func handleSelect(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: self)
        let horizontal = abs(translation.x)
        let vertical = abs(translation.y)
        let point = gesture.location(in: contentView)

        switch gesture.state {
        case .began:
            // 先记下「按到了哪个词」，此时还不选：可能只是纵向滚动的手指，等方向确定再说
            anchorID = chipID(at: point)
            didToggleAnchor = false

        case .changed:
            guard horizontal >= 6, horizontal >= vertical, let anchor = anchorID else { return }
            guard let anchorIndex = chips.firstIndex(where: { $0.id == anchor }),
                  let end = chipID(at: point),
                  let endIndex = chips.firstIndex(where: { $0.id == end }) else { return }

            // 从起点词到当前词，逐词加选（不取消已选中的）
            let lower = min(anchorIndex, endIndex)
            let upper = max(anchorIndex, endIndex)
            for index in lower...upper {
                let id = chips[index].id
                if !picked.contains(id) { onToggle?(id) }
            }
            didToggleAnchor = true

        case .ended:
            // 没进入划选（横向位移 < 6pt）→ 当成点按：toggle 这个词
            if !didToggleAnchor, let anchor = anchorID {
                onToggle?(anchor)
            }
            anchorID = nil
            didToggleAnchor = false

        case .cancelled, .failed:
            anchorID = nil
            didToggleAnchor = false

        default:
            break
        }
    }

    /// 点/划到哪个词：按词块 frame 命中；留 2pt 容差，避免词与词之间的缝漏判
    private func chipID(at point: CGPoint) -> Int? {
        var best: (id: Int, distance: CGFloat)?
        for (id, frame) in chipFrames {
            let inset = frame.insetBy(dx: -2, dy: -2)
            if inset.contains(point) {
                return id
            }
            let dx = max(frame.minX - point.x, 0, point.x - frame.maxX)
            let dy = max(frame.minY - point.y, 0, point.y - frame.maxY)
            let distance = max(dx, dy)
            if distance <= 6, best == nil || distance < best!.distance {
                best = (id, distance)
            }
        }
        return best?.id
    }

    // MARK: - UIGestureRecognizerDelegate

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // 划选手势与系统滚动 pan 并发：横向划 = 选词、纵向划 = 滚动，互不抢
        true
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        // 只有 UIPanGestureRecognizer 才有 translation(in:)；先安全转换再判位移方向
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let t = pan.translation(in: self)

        if gestureRecognizer === selectGesture {
            // 划选：横向位移 >= 纵向才启动，纵向留给滚动
            return abs(t.x) >= abs(t.y)
        }
        if gestureRecognizer === scrollView.panGestureRecognizer {
            // 滚动：纵向位移 > 横向才滚动，否则把横向划选让给 selectGesture
            return abs(t.y) > abs(t.x)
        }
        return true
    }
}

// MARK: - 滚动回调（细滚动条）

extension ChipBoardView: UIScrollViewDelegate {
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        onScroll?(scrollView.contentOffset.y, contentView.bounds.height)
    }
}



// MARK: - SwiftUI 包装

struct ChipBoardViewRepresentable: UIViewRepresentable {
    let chips: [BangChip]
    let picked: Set<Int>
    let bottomInset: CGFloat
    let onToggle: (Int) -> Void
    let onScroll: (CGFloat, CGFloat) -> Void

    func makeUIView(context: Context) -> ChipBoardView {
        let view = ChipBoardView()
        view.onToggle = onToggle
        view.onScroll = onScroll
        return view
    }

    func updateUIView(_ view: ChipBoardView, context: Context) {
        view.onToggle = onToggle
        view.onScroll = onScroll
        view.configure(chips: chips, picked: picked, bottomInset: bottomInset)
    }
}
