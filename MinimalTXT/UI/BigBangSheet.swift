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

    /// 顶部导航栏（「大爆炸」/「复制」）：固定在词块区之外、独立一层，不参与任何边缘过渡。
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
            onSetPicked: { updated in
                picked = updated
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
/// - 默认半屏（自定义 medium 0.52），可上拉到全屏（系统内置 `.large()`，连续插值两侧留白与圆角）；
/// - 半屏时背景不变暗、可透出原文；到全屏才变暗；
/// - 圆角、材质、安全区交系统；不自绘 grabber 横条；
/// - 只有顶部标题栏（「大爆炸」/「复制」那一行）能拖动 sheet；其它区域拖动不会拽走面板；
/// - 点击面板外部任意位置关闭；弹窗期间的键盘锁定由 RootView 通过 `onKeyboardLock` 接线。
final class BigBangSheetController: UIViewController, UIAdaptivePresentationControllerDelegate {
    /// 复制动作完成后关闭弹窗并交给外层（写剪贴板）。
    var onCopyDone: ((String) -> Void)?
    /// 弹窗关闭后通知外层清理状态
    var onDismissed: (() -> Void)?
    /// 弹窗出现时 true / 消失时 false：让正文编辑器锁定，防止点击面板外正文时变成第一响应者呼出键盘。
    var onKeyboardLock: ((Bool) -> Void)?

    private let hosting: UIHostingController<BigBangSheetContent>

    /// 半屏高度：略低于系统 `.medium` 的 50%，给顶部露出的原文多留一点。
    private static let mediumFraction: CGFloat = 0.52
    /// 标题栏拖动区：顶部安全区下 56pt（header 的 22 上边距 + 标题行 + 10 下边距）。
    private static let dragZoneHeight: CGFloat = 56

    /// 透明弹层：盖在底层页面（root view）之上、presented sheet 之下，
    /// 接住面板外正文区域的点击（关闭弹窗、不穿透到 UITextView 呼出键盘）。
    private let shield = UIView()
    private let shieldTap = UITapGestureRecognizer()
    /// 顶部标题栏专用的拖动切换手势（自持引用；不替换系统 sheet 手势的 delegate）
    private var dragFilter: HeaderDragFilter?
    /// 面板内容区“拖动拦截器”：让内容区的纵向拖动留在词块滚动视图里，
    /// 不让系统 sheet 的阻尼拖动手势把整块面板带着上下滑。
    private var contentBlock: ContentVerticalDragBlock?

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
        // 禁止「下滑关闭」：面板只能由标题栏拖动切档，内容区拖动不能把窗口拉走
        // （UIKit 官方开关；不拦系统手势、不建 failure requirement，不碰 v2.8 闪退区）。
        isModalInPresentation = true
        configureSheet()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 生命周期

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 必须在 present 之后挂：init 时 presentationController 还是 nil
        presentationController?.delegate = self
        onKeyboardLock?(true)
        installWindowShieldIfNeeded()
        installContentDragBlockIfNeeded()
        configureSystemDragPanIfNeeded()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // SwiftUI 承载内容首次布局可能晚于 viewDidAppear：布局后补挂一次（幂等）。
        installContentDragBlockIfNeeded()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        onKeyboardLock?(false)
        removeWindowShield()
    }

    /// 用户下滑 / 背景点击关闭（主动 dismiss 不走这里）：清理状态
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        onKeyboardLock?(false)
        removeWindowShield()
        onDismissed?()
    }

    /// `isModalInPresentation = true` 时系统下滑手势不会直接关闭面板：
    /// 若系统仍有位移尝试，这里把档位复位回当前值，保证「非标题栏拖动不改变窗口大小，也不关闭」。
    func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
        guard let sheet = sheetPresentationController,
              let current = sheet.selectedDetentIdentifier else { return }
        sheet.animateChanges {
            sheet.selectedDetentIdentifier = current
        }
    }

    // MARK: - 背景点击关闭 + 正文屏蔽层

    private func installWindowShieldIfNeeded() {
        guard shield.superview == nil,
              let host = presentationController?.presentingViewController.view
                ?? view.window?.rootViewController?.view
        else { return }
        shield.backgroundColor = .clear
        shield.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(shield)
        NSLayoutConstraint.activate([
            shield.topAnchor.constraint(equalTo: host.topAnchor),
            shield.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            shield.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            shield.bottomAnchor.constraint(equalTo: host.bottomAnchor)
        ])
        shield.accessibilityIdentifier = "bigbang.shield"

        shieldTap.addTarget(self, action: #selector(handleShieldTap(_:)))
        shieldTap.cancelsTouchesInView = true
        shield.addGestureRecognizer(shieldTap)
    }

    private func removeWindowShield() {
        shieldTap.removeTarget(self, action: #selector(handleShieldTap(_:)))
        shield.removeGestureRecognizer(shieldTap)
        shield.removeFromSuperview()
    }

    @objc private func handleShieldTap(_ gesture: UITapGestureRecognizer) {
        dismiss(animated: true) { [weak self] in
            self?.onDismissed?()
        }
    }

    // MARK: - 词块区纵向拖动拦截（不让面板随内容区下拉一起滑）

    /// 在词块滚动视图上挂「纵向拖动拦截器」：纵向拖只滚词块、到顶自己回弹，
    /// 系统 sheet 的阻尼拖动会被手势仲裁压掉，面板不再跟着内容区上下滑。
    private func installContentDragBlockIfNeeded() {
        guard contentBlock == nil,
              let board = findChipBoard(in: view)
        else { return }
        let block = ContentVerticalDragBlock()
        block.allowedScrollPan = board.scrollPanGesture
        block.allowedSelectPan = board.selectPanGesture
        block.allowedTap = board.tapGestureRecognizer
        block.attach(to: board)
        contentBlock = block
    }

    /// 在视图树里找到 SwiftUI 承载出来的 `ChipBoardView`（词块滚动区）。
    private func findChipBoard(in root: UIView) -> ChipBoardView? {
        if let board = root as? ChipBoardView { return board }
        for child in root.subviews {
            if let found = findChipBoard(in: child) { return found }
        }
        return nil
    }

    // MARK: - 仅顶部标题栏可拖动 sheet

    /// 只允许顶部标题栏区域拖动 sheet：
    /// - 不改系统 sheet 自带 drag pan 的 delegate / target / failure requirement（v2.8 闪退教训）；
    /// - 系统 sheet 在下拉到底时的「下滑关闭」依然可用，但为了「其它地方拖不走」，把系统 sheet
    ///   的滚动/拖拽处理限定住：内容区的滚动（`UIScrollView`）已经由 `ChipBoardView` 自己接管，
    ///   这里给 `presentedView` 加一个只认「标题栏起手」的 pan，由它驱动档位切换
    ///   medium ↔ large（`sheet.animateChanges`）；面板内其他区域的拖动不会被它接走，
    ///   外层 `shield` 也挡住面板外的触摸。
    private func configureSystemDragPanIfNeeded() {
        guard let presented = presentationController?.presentedView else { return }
        guard dragFilter == nil else { return }
        let topInset = max(presented.safeAreaInsets.top, view.safeAreaInsets.top)
        let filter = HeaderDragFilter(zoneMaxY: topInset + Self.dragZoneHeight)
        filter.owner = self
        filter.targetView = presented
        presented.addGestureRecognizer(filter.pan)
        dragFilter = filter
    }

    /// `HeaderDragFilter` 回调：拖动超过阈值按方向切换档位（上拉 → 全屏 large，下拉 → medium）。
    fileprivate func applyHeaderDrag(_ translation: CGPoint, phase: UIGestureRecognizer.State) {
        guard let sheet = sheetPresentationController else { return }
        let ids = sheet.detents.map(\.identifier)
        guard ids.count >= 2 else { return }
        let current = sheet.selectedDetentIdentifier ?? ids[0]
        // 仅在手势结束（松手）时按方向/位移吸附到目标档位，避免 .changed 里反复 animateChanges 抖动。
        guard phase == .ended || phase == .cancelled else { return }
        let target: UISheetPresentationController.Detent.Identifier
        if translation.y < -60 {
            target = ids.last!
        } else if translation.y > 60 {
            target = ids.first!
        } else {
            return
        }
        guard target != current else { return }
        sheet.animateChanges {
            sheet.selectedDetentIdentifier = target
            // 把内容布局也放进同一个动画事务，让词块宽度随 sheet 外框一起过渡
            self.view.layoutIfNeeded()
        }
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
        // 最大档位用系统内置 `.large()`（而不是 custom 最大高度）：系统的跟手拖动与吸附
        // 才会对「高度、两侧空隙（宽度边距）、圆角」做同一套连续插值，避免拉大时两侧留白突兀跳变。
        let large = UISheetPresentationController.Detent.large()

        sheet.detents = [medium, large]
        sheet.selectedDetentIdentifier = medium.identifier
        // 半屏不变暗，原文仍可见；拉到全屏才变暗
        sheet.largestUndimmedDetentIdentifier = medium.identifier
        // 外观按参考的系统弹窗：默认不显示 grabber 横条（点按档位、
        // 惯性吸附仍由系统 sheet 自己处理），圆角/材质也不覆写，全部系统默认
        sheet.prefersGrabberVisible = false
        // 词块区滚到底不再自动撑大全屏（避免滚动过程中面板自己变高）
        sheet.prefersScrollingExpandsWhenScrolledToEdge = false
    }
}

/// 只允许「起点在顶部标题栏带内」的纵向拖动：不碰系统 sheet 原有拖动手势的 delegate，
/// 自己挂一个 pan 到 presentedView（只在标题栏起手时激活），松手按方向切档位（medium ↔ large）。
final class HeaderDragFilter: NSObject, UIGestureRecognizerDelegate {
    let zoneMaxY: CGFloat
    weak var owner: BigBangSheetController?
    weak var targetView: UIView?
    let pan = UIPanGestureRecognizer()

    init(zoneMaxY: CGFloat) {
        self.zoneMaxY = zoneMaxY
        super.init()
        pan.addTarget(self, action: #selector(handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan, let view = targetView ?? pan.view else { return false }
        // 只允许「从标题栏带起手」的纵向拖动：
        // - 起点必须在顶部标题栏（安全区下 56pt）；
        // - 以纵向位移为主，拖过词块区等其它地方不接。
        // 这样系统 sheet 本来就不响应面板内部其它区域的拖动，面板也不会被拖走。
        let originY = pan.location(in: view).y - pan.translation(in: view).y
        let t = pan.translation(in: view)
        return originY >= 0 && originY <= zoneMaxY && abs(t.y) >= abs(t.x)
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard let view = targetView ?? gesture.view else { return }
        owner?.applyHeaderDrag(gesture.translation(in: view), phase: gesture.state)
    }
}

/// 词块区的「纵向拖动拦截器」：挂在词块滚动视图上。
/// 它在纵向拖动时进入 began 状态，本身不做任何位移，只靠手势仲裁把系统 sheet 自带的
/// 阻尼拖动「压掉」（拦截器优先识别、系统拖动手势不得与之并发），同时用
/// `shouldRecognizeSimultaneouslyWith` 放行词块滚动视图自己的 pan 与横向划选 pan：
/// - 纵向拖 = 词块滚动/到顶回弹（仍然滚动，但不再把面板拖下去）；
/// - 横向拖 = 划选（原样工作）；
/// - 点按 = toggle（原样工作）。
/// 注意：不改系统 sheet drag pan 的 delegate / target / failure requirement（v2.8 闪退教训）。
final class ContentVerticalDragBlock: NSObject, UIGestureRecognizerDelegate {
    let pan = UIPanGestureRecognizer()
    /// 放行并发的手势：词块滚动视图自己的 `panGestureRecognizer`，以及横向划选用的 pan。
    weak var allowedScrollPan: UIGestureRecognizer?
    weak var allowedSelectPan: UIGestureRecognizer?
    /// 点按手势：tap 本身与 pan 不冲突，但保守起见一并放行。
    weak var allowedTap: UIGestureRecognizer?

    override init() {
        super.init()
        pan.maximumNumberOfTouches = 1
        pan.cancelsTouchesInView = false
        pan.delaysTouchesBegan = false
        pan.delaysTouchesEnded = false
        pan.delegate = self
    }

    /// 挂到词块滚动视图上：起手位置天然是词块内容区，不会碰到标题栏与「复制」按钮。
    func attach(to view: UIView) {
        view.addGestureRecognizer(pan)
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan, let view = pan.view else { return false }
        let t = pan.translation(in: view)
        // 纵向为主才拦截；横向留给划选/点按。
        return abs(t.y) >= abs(t.x)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // 只放行词块区自己的手势：
        // - scrollView 的 pan：纵向滚动/回弹照常；
        // - 横向划选的 select pan：横向划选照常（它不参与纵向拖动，不会带走面板）。
        // 系统 sheet 的拖动手势不并发 → 被拦截器压制，面板不会被词块区拖动带走。
        if let allowed = allowedScrollPan, otherGestureRecognizer === allowed { return true }
        if let select = allowedSelectPan, otherGestureRecognizer === select { return true }
        if let tap = allowedTap, otherGestureRecognizer === tap { return true }
        return false
    }

    /// 让「外部的」pan（尤其是系统 sheet 的拖动 pan）必须等拦截器失败后才能开始：
    /// 拦截器进入 began 后，系统拖动 pan 就不会启动 → 面板不会被内容区拖动带走。
    /// 白名单内的词块手势（滚动 pan / 划选 pan / 点按）不受影响。
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan else { return false }
        if otherGestureRecognizer === allowedScrollPan
            || otherGestureRecognizer === allowedSelectPan
            || otherGestureRecognizer === allowedTap {
            return false
        }
        // 只约束「不在词块滚动视图上的 pan」（系统 sheet 的拖动手势挂在容器/呈现视图上，
        // 或挂在被拖动视图上）；同一视图上的手势不管，避免和滚动视图自己的 pan 互相卡死。
        guard otherGestureRecognizer is UIPanGestureRecognizer,
              otherGestureRecognizer !== pan,
              otherGestureRecognizer.view !== pan.view
        else { return false }
        return true
    }
}

// MARK: - 词区块（UIScrollView 承载，点按/划动逐词选中）

/// 词块的「大爆炸」区域：
/// - 垂直滚动（内容超出时）：`UIScrollView.panGestureRecognizer`；
/// - 选中：自己加 `UIPanGestureRecognizer`，位移超过 6pt 才进入划选（点按 toggle）；
/// - 划选：按下时先看**起手词**是否已选中，决定本次手势的模式：
///   - 起手未选 → 添加模式：路径内全部设为选中；与已选词重合时保持选中（不翻转）；
///   - 起手已选 → 取消模式：路径内全部设为未选中；未选中的词保持未选。
///   指尖缩回/往回划时路径变短，扩进去的词按同一模式恢复 baseline（回划可取消）。
///   即「不是互斥翻转，而是看最开始点的那一个是选中还是未选中」。
/// - `gestureRecognizerShouldBegin` 按位移方向分工：横向划 = 选词，纵向划 = 滚动。
///   划选开始后冻结 `scrollView.isScrollEnabled = false`，结束后恢复，避免边选边滚。
/// - 注：用户要求「划动取消选中、点按取消选中」为 v3.1 build 14 新增，代码已按新语义重写。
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

    /// 首次布局 / 重建词块后，把词块对齐到顶部渐隐带之下（首行不被渐隐压住）
    private var pendingTopSnap = true

    private var anchorID: Int?
    /// 划选开始前（按下时）的选中集合，作为本次手势的 baseline，回划可恢复。
    private var pickedBeforeDrag: Set<Int>?
    /// 本次划选是否为「取消模式」：由起手词按下时是否已选中决定（已选 → 取消，未选 → 添加）。
    private var dragRemoving = false
    /// 当前划选手势已套用的路径集合（只在路径变化时回写，避免来回拖反复闪）。
    private var appliedRange: Set<Int> = []
    private weak var selectGesture: UIPanGestureRecognizer?
    private weak var tapGesture: UITapGestureRecognizer?

    /// 词块滚动视图的 pan（供词块区拖动拦截器做并发白名单；不暴露 scrollView 本身）
    var scrollPanGesture: UIGestureRecognizer { scrollView.panGestureRecognizer }
    /// 横向划选手势（同上，白名单放行）
    var selectPanGesture: UIGestureRecognizer? { selectGesture }
    /// 点按手势（同上，白名单放行）
    var tapGestureRecognizer: UIGestureRecognizer? { tapGesture }

    var onSetPicked: ((Set<Int>) -> Void)?
    var onScroll: ((CGFloat, CGFloat) -> Void)?

    private static let chipFont = UIFont.systemFont(ofSize: 15)
    private static let horizontalPadding: CGFloat = 22
    private static let spacing: CGFloat = 5
    private static let lineSpacing: CGFloat = 5
    /// 词块高度：贴近字高（15pt 字 + 上下各约 7pt），单字词块约 29×30pt，接近窄正方形
    private static let chipMinHeight: CGFloat = 30
    /// 顶部/底部边缘过渡的渐隐高度（同时用作滚动区 contentInset，让首末行默认不被淡掉）
    private static let topFadeHeight: CGFloat = 16
    private static let bottomFadeHeight: CGFloat = 22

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
        // 始终允许纵向回弹：滚到顶继续下拉时由 scrollView 自己回弹，
        // 而不是把手势交给系统 sheet（防止「按着词块往下拉，把面板一起带下去」）
        scrollView.alwaysBounceVertical = true
        scrollView.contentInsetAdjustmentBehavior = .never
        // 顶部/底部各留出一段「过渡专用留白」：只有滚动进入这段的词块文字才参与渐隐，
        // 首行与末行默认位置清晰，不与边缘过渡重合；上面的「大爆炸 / 复制」导航栏完全不受影响。
        scrollView.contentInset = UIEdgeInsets(
            top: Self.topFadeHeight, left: 0, bottom: Self.bottomFadeHeight, right: 0
        )
        scrollView.delegate = self
        addSubview(scrollView)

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

        // 选中：按下定位词，横向位移超过阈值后划选，纵向交给滚动
        let select = UIPanGestureRecognizer(target: self, action: #selector(handleSelect(_:)))
        select.minimumNumberOfTouches = 1
        select.maximumNumberOfTouches = 1
        select.delegate = self
        scrollView.addGestureRecognizer(select)
        selectGesture = select

        // 点按：独立的 tap 才稳定命中（pan 需位移才识别，纯点按靠 .ended 不可靠）
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.numberOfTapsRequired = 1
        tap.cancelsTouchesInView = false
        tap.delegate = self
        scrollView.addGestureRecognizer(tap)
        tapGesture = tap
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

        pendingTopSnap = true
        for chip in chips {
            let label = UILabel()
            label.text = chip.text
            label.font = Self.chipFont
            label.textAlignment = .center
            label.layer.cornerRadius = 7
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
            let horizontal: CGFloat = chip.isPunctuation ? 5 : 7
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
        if pendingTopSnap {
            pendingTopSnap = false
            let top = scrollView.contentInset.top
            scrollView.setContentOffset(CGPoint(x: 0, y: -top), animated: false)
        }
        updateEdgeFade()
    }

    /// 词块区上下边缘的固定柔和渐隐（与首页 `SoftEdgeTextView` 同款做法）：
    /// 不再随「是否可滚动」或滚动位置收起——内容没填满半屏时，往上滑也能看到边缘模糊过渡。
    private func updateEdgeFade() {
        let size = bounds.size
        guard size.height > 1 else { return }
        let height = size.height

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        edgeFadeLayer.frame = bounds
        let topStop = min(Self.topFadeHeight / height, 0.45)
        let bottomStop = max(1 - Self.bottomFadeHeight / height, topStop)
        edgeFadeLayer.locations = [0, NSNumber(value: topStop), NSNumber(value: bottomStop), 1]
        CATransaction.commit()
    }

    // MARK: - 手势（v3.1 build 14：可回划取消 / 点按 toggle）

    @objc private func handleSelect(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: self)
        let point = gesture.location(in: contentView)

        switch gesture.state {
        case .began:
            // 先记 anchor：可能只是纵向滚动的手指（方向由 gestureRecognizerShouldBegin 把关），
            // 位移没到 6pt 前不写 picked，避免误选/误取消。
            anchorID = chipID(at: point)
            pickedBeforeDrag = picked
            appliedRange = []
            // 关键：看起手词是否已选中来决定整次手势的模式（而不是与已有选中互斥翻转）
            dragRemoving = anchorID.map { picked.contains($0) } ?? false
            // 划选开始：冻结滚动，手指往任何方向拖都只扩选、不滚字
            scrollView.isScrollEnabled = false

        case .changed:
            let moved = max(abs(translation.x), abs(translation.y))
            guard moved >= 6, let anchor = anchorID,
                  let anchorIndex = chips.firstIndex(where: { $0.id == anchor }),
                  let end = chipID(at: point),
                  let endIndex = chips.firstIndex(where: { $0.id == end }),
                  let baseline = pickedBeforeDrag else { return }
            // 路径 = anchor..当前词；只在路径变化时回写，每次都从 baseline 重算：
            // - 起点未选（添加模式）：baseline ∪ 路径（已选的重合部分保持选中，不翻转）
            // - 起点已选（取消模式）：baseline \ 路径（未选中的词保持未选）
            // 指尖缩回（路径变短）时，之前扩进去的词自然按同一模式恢复基线。
            let lower = min(anchorIndex, endIndex)
            let upper = max(anchorIndex, endIndex)
            let path = Set((lower...upper).map { chips[$0].id })
            guard path != appliedRange else { return }
            appliedRange = path
            var target = baseline
            if dragRemoving {
                target.subtract(path)
            } else {
                target.formUnion(path)
            }
            if target != picked {
                // 先本地更新：SwiftUI 回灌前连续 .changed 也能拿到最新基线
                picked = target
                onSetPicked?(target)
            }

        case .ended:
            // 点按由独立 tap 手势负责（见 handleTap）；这里只收尾划选
            endSelection()

        case .cancelled, .failed:
            endSelection()

        default:
            break
        }
    }

    /// 点按词块：切换该词选中状态（未选→选，已选→取消，与滑动选词无关）。
    /// 用独立 `UITapGestureRecognizer`：pan 需位移才识别，纯点按拿不到 `.ended`。
    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let point = gesture.location(in: contentView)
        guard let id = chipID(at: point) else { return }
        var target = picked
        if target.contains(id) {
            target.remove(id)
        } else {
            target.insert(id)
        }
        if target != picked {
            picked = target
            onSetPicked?(target)
        }
    }

    /// 结束划选：清掉起点、恢复纵向滚动（已选中的词保持不变）
    private func endSelection() {
        anchorID = nil
        pickedBeforeDrag = nil
        dragRemoving = false
        appliedRange = []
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
        // 折算成「去掉顶部过渡留白后的位移 / 含上下留白的内容总高」，细滚动条首尾与渐隐留白对齐
        let offset = scrollView.contentOffset.y + scrollView.contentInset.top
        let total = scrollView.contentSize.height
            + scrollView.contentInset.top + scrollView.contentInset.bottom
        onScroll?(offset, total)
    }
}

// MARK: - SwiftUI 包装

struct ChipBoardViewRepresentable: UIViewRepresentable {
    let chips: [BangChip]
    let picked: Set<Int>
    let onSetPicked: (Set<Int>) -> Void
    let onScroll: (CGFloat, CGFloat) -> Void

    func makeUIView(context: Context) -> ChipBoardView {
        let view = ChipBoardView()
        view.onSetPicked = onSetPicked
        view.onScroll = onScroll
        return view
    }

    func updateUIView(_ view: ChipBoardView, context: Context) {
        view.onSetPicked = onSetPicked
        view.onScroll = onScroll
        view.configure(chips: chips, picked: picked, bottomInset: 0)
    }
}
