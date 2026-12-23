import SwiftUI
import UIKit

/// 大爆炸内容：嵌在系统原生 `UISheetPresentationController` 里。
///
/// 面板的拖动、吸附、圆角、grabber、背景缩放变暗全部由系统提供（和「文件」App 的弹窗一致）。
/// 这里只负责内容：标题栏 + 词块区（点按/划动逐词选中、细滚动条）。
struct BigBangSheetContent: View {
    let payload: BangPayload
    var onCopy: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: Set<Int> = []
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
        VStack(spacing: 0) {
            header
            chipBoard
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // 不铺自定义底色：露出系统 sheet 自己的材质（iOS 26 Liquid Glass），
        // 与「文件」等系统弹窗一致；顶部横条也交回系统 grabber
        .onDisappear {
            hideIndicatorTask?.cancel()
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("大爆炸")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)

            Spacer()

            Button {
                onCopy(selectedText)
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
        // 参考系统弹窗（「文件」/ TxtEdit 同款）：顶部不画横条、不摆 grabber，
        // 留出与系统大圆角匹配的呼吸空间，拖动/吸附仍由系统 sheet 手势负责
        .padding(.top, 22)
        .padding(.bottom, 10)
    }

    /// 词块区：原生 UIScrollView + 自加手势，实现「点按选中 / 横向划动逐词选中」。
    private var chipBoard: some View {
        ChipBoardViewRepresentable(
            chips: payload.chips,
            picked: picked,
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

    /// 自绘细滚动条：比系统滚动条更细（3pt），滚动时才浮现，静止 0.6s 后淡出。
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
                .frame(maxWidth: .infinity, alignment: .trailing)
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

// MARK: - 系统原生 sheet 承载

/// 大爆炸弹窗：用系统 `UISheetPresentationController`（与「文件」App 同款原生 sheet）。
/// - 默认半屏（`.medium`），可上拉到接近全屏（自定义 large，留出顶部安全区）；
/// - 半屏时背景不变暗、可透出原文；到全屏才变暗；
/// - 自带系统 grabber：点按 / 拖动跟手、惯性、吸附、橡胶带全部由系统实现；
/// - 背景缩放变暗、圆角、底部安全区适配也都由系统处理。
final class BigBangSheetController: UIViewController, UIAdaptivePresentationControllerDelegate {
    /// 复制动作完成后关闭弹窗并交给外层（写剪贴板）。
    var onCopyDone: ((String) -> Void)?
    /// 弹窗关闭后通知外层清理状态
    var onDismissed: (() -> Void)?

    private let hosting: UIHostingController<BigBangSheetContent>

    /// 半屏高度：略低于系统 `.medium` 的 50%，给顶部露出的原文多留一点。
    private static let mediumFraction: CGFloat = 0.52

    init(chips: [BangChip]) {
        hosting = UIHostingController(
            rootView: BigBangSheetContent(payload: BangPayload(chips: chips), onCopy: { _ in })
        )
        super.init(nibName: nil, bundle: nil)
        hosting.view.backgroundColor = .clear
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(hosting)
        view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        hosting.didMove(toParent: self)
        hosting.rootView.onCopy = { [weak self] value in
            guard let self else { return }
            self.onCopyDone?(value)
            self.dismiss(animated: true) { [weak self] in
                self?.onDismissed?()
            }
        }
        modalPresentationStyle = .pageSheet
        configureSheet()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - UIAdaptivePresentationControllerDelegate

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 必须在 present 之后挂：init 时 presentationController 还是 nil
        presentationController?.delegate = self
    }

    /// 用户下滑手势把弹窗关掉时清理状态（复制按钮是主动 dismiss，不走这里）
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        onDismissed?()
    }

    private func configureSheet() {
        guard let sheet = sheetPresentationController else { return }

        // 高度解析：以 sheet 的「包含安全区的最大高度」为基准换算比例，
        // 分辨率、分屏、旋转变化时系统会重新调用，得到对应高度。
        // 注意：闭包返回 CGFloat?（可空），这里显式给出非可选值
        let medium = UISheetPresentationController.Detent.custom(
            identifier: .init("bigbang.medium")
        ) { context -> CGFloat? in
            (context.maximumDetentValue * Self.mediumFraction).rounded()
        }
        // 最大档位直接用系统最大高度：和官方全屏 sheet 一样贴到顶部、
        // 保留系统圆角与安全区，不再手动减 44 露出底层
        let large = UISheetPresentationController.Detent.custom(
            identifier: .init("bigbang.large")
        ) { context -> CGFloat? in
            context.maximumDetentValue
        }

        sheet.detents = [medium, large]
        sheet.selectedDetentIdentifier = medium.identifier
        // 半屏不变暗，原文仍可见；拉到全屏才变暗
        sheet.largestUndimmedDetentIdentifier = medium.identifier
        // 外观按参考的系统弹窗：默认不显示 grabber 横条（拖动、点按档位、
        // 惯性吸附仍由系统 sheet 自己处理），圆角/材质也不覆写，全部系统默认
        sheet.prefersGrabberVisible = false
        // 词块区滚到底不再自动撑大全屏（避免滚动过程中面板自己变高）
        sheet.prefersScrollingExpandsWhenScrolledToEdge = false
    }
}

// MARK: - 词区块（UIScrollView 承载，点按/划动逐词选中）

/// 词块的「大爆炸」区域：
/// - 垂直滚动（内容超出时）：`UIScrollView.panGestureRecognizer`；
/// - 选中：自己加一个 `UIPanGestureRecognizer`（`minimumNumberOfTouches = maximumNumberOfTouches = 1`），
///   位移取「起点 + translation」，水平位移超过 6pt 才进入划选，按下点直接命中词、划到哪选到哪；
/// - 两个手势并发、互不抢：由 `gestureRecognizerShouldBegin` 按位移方向分工——横向划 = 选词，纵向划 = 滚动。
/// - 纵向拖「内容区」时，列表滚到底后由系统 sheet 接管（面板跟手收缩），和原生弹窗一致。
final class ChipBoardView: UIView, UIGestureRecognizerDelegate {
    private let scrollView = UIScrollView()
    private let contentView = UIView()

    private let edgeFadeLayer = CAGradientLayer()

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

        // 边缘柔化：词块滚动区顶部/底部渐隐淡出（和首页同样的渐隐做法，不用实色遮罩）
        edgeFadeLayer.colors = [
            UIColor.clear.cgColor,
            UIColor.black.cgColor,
            UIColor.black.cgColor,
            UIColor.clear.cgColor
        ]
        edgeFadeLayer.startPoint = CGPoint(x: 0.5, y: 0)
        edgeFadeLayer.endPoint = CGPoint(x: 0.5, y: 1)
        layer.mask = edgeFadeLayer

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.backgroundColor = .clear
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceVertical = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = self
        addSubview(scrollView)

        contentView.backgroundColor = .clear
        contentView.translatesAutoresizingMaskIntoConstraints = true
        scrollView.addSubview(contentView)

        // 只约束滚动容器自身；内容用 frame + contentSize 手动布局。
        // 曾把 contentView 的 top/bottom 约束到 contentLayoutGuide，但它的子视图（词块）
        // 是按 frame 排的、没有任何 Auto Layout 约束，Auto Layout 会把内容高度算成 0，
        // contentSize 被重置 → 词块区滚不动（这就是上一版上下滑不动的根因）。
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        // 选中：按下就定位到词，划动距离超过阈值后扩选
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
        let contentHeight = max(y + bottomInset + 20, 0)
        contentView.frame = CGRect(x: 0, y: 0, width: width, height: contentHeight)
        let target = CGSize(width: width, height: contentHeight)
        if scrollView.contentSize != target {
            scrollView.contentSize = target
        }
        updateEdgeFade()
    }

    /// 词块区上下边缘的渐隐：只在「还有内容可滚」的一侧出现（iOS 26 系统滚边效果的做法）；
    /// 滚到顶/底或内容不足一屏时自动收掉，避免首行/末行被白白淡掉。
    private func updateEdgeFade() {
        let size = bounds.size
        guard size.height > 1 else { return }
        let offset = max(scrollView.contentOffset.y, 0)
        let maxOffset = max(scrollView.contentSize.height - size.height, 0)
        let scrollable = maxOffset > 0.5
        let topFade: CGFloat = scrollable ? min(14, offset) : 0
        let bottomFade: CGFloat = scrollable ? min(22, max(maxOffset - offset, 0)) : 0

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        edgeFadeLayer.frame = bounds
        let height = size.height
        let topStop = topFade <= 0 ? 0 : min(topFade / height, 0.45)
        let bottomStop = bottomFade <= 0 ? 1 : max(1 - bottomFade / height, topStop)
        edgeFadeLayer.locations = [0, NSNumber(value: topStop), NSNumber(value: bottomStop), 1]
        CATransaction.commit()
    }

    // MARK: - 手势（已固化：点按 / 滑动选词与冻结滚动逻辑已跑通，不要改动）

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
            // 划选开始：冻结滚动，手指往任何方向拖都只扩选、不滚字
            scrollView.isScrollEnabled = false

        case .changed:
            let moved = max(horizontal, vertical)
            guard moved >= 6, let anchor = anchorID else { return }
            guard let anchorIndex = chips.firstIndex(where: { $0.id == anchor }),
                  let end = chipID(at: point),
                  let endIndex = chips.firstIndex(where: { $0.id == end }) else { return }

            // 从起点词到当前词，逐词加选（不取消已选中的）；纵向移动同样有效
            let lower = min(anchorIndex, endIndex)
            let upper = max(anchorIndex, endIndex)
            for index in lower...upper {
                let id = chips[index].id
                if !picked.contains(id) { onToggle?(id) }
            }
            didToggleAnchor = true

        case .ended:
            // 只有「几乎没移动」才当成点按：toggle 这个词；拖动过就不动已选中的词
            let moved = max(horizontal, vertical)
            if !didToggleAnchor, moved < 6, let anchor = anchorID {
                onToggle?(anchor)
            }
            endSelection()

        case .cancelled, .failed:
            endSelection()

        default:
            break
        }
    }

    /// 结束划选：清掉起点、恢复纵向滚动（已选中的词保持不变）
    private func endSelection() {
        anchorID = nil
        didToggleAnchor = false
        if !scrollView.isScrollEnabled {
            scrollView.isScrollEnabled = true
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
        // select（划选）与 scrollView 的滚动可以并发：横向划 = 选词，纵向划 = 滚动。
        // 其余（尤其 scrollView.pan 与系统 sheet 的拖动 pan）不并发。
        let a = gestureRecognizer
        let b = otherGestureRecognizer
        if (a === selectGesture && b === scrollView.panGestureRecognizer)
            || (b === selectGesture && a === scrollView.panGestureRecognizer) {
            return true
        }
        return false
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        // 只有 UIPanGestureRecognizer 才有 translation(in:)；先安全转换再判位移方向
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let t = pan.translation(in: self)

        if gestureRecognizer === selectGesture {
            // 划选：横向位移 >= 纵向才启动，纵向留给滚动/收面板
            return abs(t.x) >= abs(t.y)
        }
        if gestureRecognizer === scrollView.panGestureRecognizer {
            // 滚动：纵向位移 > 横向才滚；横向划选交给 selectGesture
            return abs(t.y) > abs(t.x)
        }
        return true
    }
}

// MARK: - 滚动回调（细滚动条）

extension ChipBoardView: UIScrollViewDelegate {
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        updateEdgeFade()
        onScroll?(scrollView.contentOffset.y, contentView.bounds.height)
    }
}

// MARK: - SwiftUI 包装

struct ChipBoardViewRepresentable: UIViewRepresentable {
    let chips: [BangChip]
    let picked: Set<Int>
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
        view.configure(chips: chips, picked: picked, bottomInset: 0)
    }
}
