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

            copyButton
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: picked.count)
        }
        .padding(.horizontal, 22)
        // 参考系统弹窗（「文件」/ TxtEdit 同款）：顶部不画横条、不摆 grabber，
        // 留出与系统大圆角匹配的呼吸空间，拖动/吸附仍由系统 sheet 手势负责
        .padding(.top, 22)
        .padding(.bottom, 10)
    }

    /// iOS 26 系统 Liquid Glass 胶囊按钮：只有「复制」两个字，不加图标与自定义底色。
    /// 工程部署目标为 iOS 17，用 `#available` 保护，低版本退回系统默认按钮样式。
    @ViewBuilder
    private var copyButton: some View {
        if #available(iOS 26.0, *) {
            Button("复制") { onCopy(selectedText) }
                .buttonStyle(.glass)
                .disabled(picked.isEmpty)
        } else {
            Button("复制") { onCopy(selectedText) }
                .disabled(picked.isEmpty)
        }
    }

    /// 词块区：原生 UIScrollView + 自加手势，实现「点按选中 / 横向划动逐词选中」。
    /// 必须铺满标题栏以下的整个 sheet 高度：① 底部没有任何附加遮罩，词块与内容自然延伸到弹窗底边；
    /// ② 切档时 `ChipBoardView.bounds.height` 才会随 sheet 连续变化，过渡期冻结与不透明背衬才能真正触发
    ///（此前没有这一行，词块区按内容高度布局、切档时高度不变，两套过渡期方案都从未生效）。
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
        .frame(maxHeight: .infinity)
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
/// - 默认半屏（自定义 medium 0.52），可上拉到全屏（系统内置 `.large()`）；
/// - 半屏时背景不变暗、可透出原文；到全屏才变暗；
/// - 跟手拖拽、初始速度吸附、弹簧阻尼、圆角/两侧留白连续插值全部使用系统 sheet 自带手势（不手写动画、不覆写系统 spring）；
/// - 圆角、材质、安全区交系统；不自绘 grabber 横条；
/// - 系统原生拖动仅响应顶部标题栏（「大爆炸」/「复制」那一行）起手；内容区起手由 `ContentVerticalDragBlock` 仲裁，只滚词块不带走面板；
/// - 下滑到半屏继续下拉不会关闭（`isModalInPresentation = true`）；点击面板外部任意位置关闭；弹窗期间的键盘锁定由 RootView 通过 `onKeyboardLock` 接线。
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
    /// 透明弹层：盖在底层页面（root view）之上、presented sheet 之下，
    /// 接住面板外正文区域的点击（关闭弹窗、不穿透到 UITextView 呼出键盘）。
    private let shield = UIView()
    private let shieldTap = UITapGestureRecognizer()
    /// 面板内容区“拖动拦截器”：让内容区的纵向拖动留在词块滚动视图里，
    /// 不让系统 sheet 的阻尼拖动手势把整块面板带着上下滑。
    /// 标题栏切档则直接用系统 sheet 自带 drag pan，详见下方「标题栏切档」注释。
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

    /// App 进入后台 / 即将被关闭时主动收起弹窗：
    /// 先同步通知外层置空 `@State` 引用（后台 dismiss 的 completion 可能延后到回前台，
    /// 放在 completion 里会让按钮晚一帧恢复），再无动画立即 dismiss；
    /// `viewWillDisappear` 同步清理 shield 与键盘锁。
    func dismissForAppBackground() {
        guard presentingViewController != nil, !isBeingDismissed else { return }
        onDismissed?()
        onDismissed = nil
        dismiss(animated: false)
    }

    /// 供 `AppDelegate.applicationDidEnterBackground(_:)` 调用：
    /// 从当前呈现链里找到大爆炸弹窗并同步收起，赶在系统拍 App 切换器快照之前完成清理。
    static func dismissActiveForBackground() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }
            ?? scenes.first?.windows.first
        var current = window?.rootViewController
        while let controller = current {
            if let bang = controller as? BigBangSheetController {
                bang.dismissForAppBackground()
                return
            }
            current = controller.presentedViewController
        }
    }

    // MARK: - 生命周期

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // 必须在 present 之后挂：init 时 presentationController 还是 nil
        presentationController?.delegate = self
        onKeyboardLock?(true)
        installWindowShieldIfNeeded()
        installContentDragBlockIfNeeded()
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

    /// `isModalInPresentation = true` 时，半屏继续下拉不会关闭面板，系统按原生弹簧回弹；
    /// 这里把档位复位回当前值兜底，保证「下滑不关闭、档位不漂移」。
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
        block.board = board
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

    // MARK: - 标题栏切档：交还系统原生 sheet 手势

    /// 系统 `UISheetPresentationController` 自带 drag pan 挂在 `presentedView` 上：
    /// - 手指在标题栏起手时跟手拖动、按松手速度吸附 medium / large，动画与两侧留白/圆角插值全由系统提供；
    /// - `ContentVerticalDragBlock` 只挂在词块区 `ChipBoardView`，拦住内容区起手拖动，
    ///   而标题栏不在其视图树内 → 系统原生拖动手势在标题栏完全生效；
    /// - 不改系统 drag pan 的 delegate / target / failure requirement（v2.8 闪退教训），
    ///   也不手写 `animateChanges` 切档（避免松手硬切、丢跟手物理感）。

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

/// 词块区的「起手守卫」：挂在 `ChipBoardView` 上，本身不做任何位移。
/// 只靠手势仲裁压掉系统 sheet 自带的 drag pan，让**从词块起手的任意方向滑动**都进入划选：
/// - `gestureRecognizerShouldBegin` 还原起手点，只有落在词块上才启动（横/纵/斜不限）；
/// - 起手在空白处或标题栏时不启动 → 系统原生跟手拖拽与弹簧感完全保留；
/// - `shouldRecognizeSimultaneouslyWith` 放行词块自己的滚动 pan / 划选 pan / 点按 tap；
/// - 不替换系统 sheet drag pan 的 delegate / target，只让外部 pan 等本守卫失败（v2.8 闪退教训）。
final class ContentVerticalDragBlock: NSObject, UIGestureRecognizerDelegate {
    let pan = UIPanGestureRecognizer()
    /// 供起手点命中判定（不影响白名单手势）
    weak var board: ChipBoardView?
    /// 放行并发的手势：词块滚动视图自己的 `panGestureRecognizer`，以及划选用的 pan。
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

    /// 挂到 `ChipBoardView` 上：起手位置天然是词块内容区，不会碰到标题栏与「复制」按钮。
    func attach(to view: UIView) {
        view.addGestureRecognizer(pan)
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan, let view = pan.view, let board else { return false }
        let loc = pan.location(in: view)
        let t = pan.translation(in: view)
        let origin = CGPoint(x: loc.x - t.x, y: loc.y - t.y)
        // 仅「起手点落在词块上」才启用守卫（不限方向）：压住系统 sheet 拖动，让任意方向滑动都进划选。
        // 空白处 / 标题栏起手不启用，系统原生跟手拖拽照常。
        return board.isOnChip(at: origin)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // 只放行词块区自己的手势（滚动 pan / 划选 pan / 点按），系统 sheet 拖动不并发。
        if let allowed = allowedScrollPan, otherGestureRecognizer === allowed { return true }
        if let select = allowedSelectPan, otherGestureRecognizer === select { return true }
        if let tap = allowedTap, otherGestureRecognizer === tap { return true }
        return false
    }

    /// 让「外部的」pan（尤其是系统 sheet 的拖动 pan）必须等本守卫失败后才能开始：
    /// 守卫只在词块起手时进入 began → 仅此时系统拖动被压掉；其余情况守卫立刻失败，系统拖动不受影响。
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan else { return false }
        if otherGestureRecognizer === allowedScrollPan
            || otherGestureRecognizer === allowedSelectPan
            || otherGestureRecognizer === allowedTap {
            return false
        }
        // 只约束「不在同一视图上的 pan」，同视图手势不管，避免与滚动视图自己的 pan 互相卡死。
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
/// - 起手点落在词块上 → 横/纵/斜任意方向都优先进入划选，开始后冻结
///   `scrollView.isScrollEnabled = false`，结束后恢复，避免边选边滚、也不被系统 sheet 抢走；
///   起手在空白处 → 不进划选，交给滚动 / 系统 sheet 原生拖动。
/// - 注：用户要求「划动取消选中、点按取消选中」为 v3.1 build 14 新增，代码已按新语义重写。
final class ChipBoardView: UIView, UIGestureRecognizerDelegate {
    private let scrollView = UIScrollView()
    private let contentView = UIView()

    private let edgeFadeLayer = CAGradientLayer()

    private var chips: [BangChip] = []
    private var picked: Set<Int> = []

    private var chipViews: [Int: UILabel] = [:]
    /// 仅切档过渡期显示的不透明背衬：静止态隐藏，词块仍完全由系统语义色绘制
    private var chipBackdrops: [Int: UIView] = [:]
    private var chipFrames: [Int: CGRect] = [:]
    private var layoutWidth: CGFloat = 0

    /// 首次布局 / 重建词块后，把词块对齐到顶部渐隐带之下（首行不被渐隐压住）
    private var pendingTopSnap = true

    /// medium ↔ large 切档期间的系统高度插值：摘掉 `layer.mask` 离屏合成，并临时启用
    /// 不透明词块背衬，避开半透明 `secondarySystemFill` 被 sheet 材质插值重解析而瞬亮。
    /// 静止态与滚动词块时高度不变：背衬隐藏、mask 保持原样，全部交回系统语义色。
    private var lastDetentHeight: CGFloat = -1
    private var isDetentMaskFrozen = false
    private var maskRestoreWorkItem: DispatchWorkItem?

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
    /// 仅顶部边缘过渡高度（词块滚到上方导航栏时淡出；底部不做遮罩，内容自然到底）
    private static let topFadeHeight: CGFloat = 16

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

        // 仅顶部柔化：词块向上滚入「大爆炸 / 复制」导航栏时淡出；底部不加遮罩，自然显示到底
        edgeFadeLayer.colors = [UIColor.clear.cgColor, UIColor.black.cgColor]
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
        // 顶部预留渐隐带：只有滚动进入这段的词块文字才淡出，首行默认位置清晰；
        // 底部不设过渡留白与遮罩，词块自然显示到弹窗底部。
        scrollView.contentInset = UIEdgeInsets(
            top: Self.topFadeHeight, left: 0, bottom: 0, right: 0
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

    func configure(chips: [BangChip], picked: Set<Int>) {
        let chipsChanged = chips.map(\.id) != self.chips.map(\.id)
        self.chips = chips
        self.picked = picked

        if chipsChanged {
            rebuildChipViews()
        }
        applyPickedStyles()
    }

    private func rebuildChipViews() {
        chipViews.values.forEach { $0.removeFromSuperview() }
        chipBackdrops.values.forEach { $0.removeFromSuperview() }
        chipViews.removeAll()
        chipBackdrops.removeAll()
        chipFrames.removeAll()

        pendingTopSnap = true
        layoutWidth = -1 // 强制下一次 layoutSubviews 重排
        for chip in chips {
            let backdrop = UIView()
            backdrop.layer.cornerRadius = 7
            backdrop.layer.cornerCurve = .continuous
            backdrop.isHidden = true
            backdrop.isUserInteractionEnabled = false
            contentView.addSubview(backdrop)
            chipBackdrops[chip.id] = backdrop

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
        if isDetentMaskFrozen {
            setDetentBackdrops(true)
        }
    }

    /// 静止态：词块一律使用系统自带语义色（与 build 19 一致）：
    /// 未选中背景 `secondarySystemFill`、文字 `.label` / `.secondaryLabel`，
    /// 选中态 `UIColor.tintColor` + `.white`；深浅外观、材质与切档全部交系统管理。
    private func applyStyle(_ chip: BangChip) {
        guard let label = chipViews[chip.id] else { return }
        let on = picked.contains(chip.id)
        label.textColor = on ? .white : (chip.isPunctuation ? .secondaryLabel : .label)
        label.backgroundColor = on
            ? UIColor.tintColor
            : (chip.isPunctuation ? .clear : .secondarySystemFill)
    }

    /// 过渡期不透明等效底色：从系统语义色按当前外观实时合成（不写死全局 RGB），
    /// 用不透明的 `tertiarySystemBackground` 叠上半透明 `secondarySystemFill`，
    /// 视觉与静止态一致，但不随 sheet 材质插值重新解析，避免「亮一下」。
    private static func opaqueChipFill(for traits: UITraitCollection) -> CGColor {
        func components(_ color: UIColor) -> (CGFloat, CGFloat, CGFloat, CGFloat) {
            let resolved = color.resolvedColor(with: traits)
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            resolved.getRed(&r, green: &g, blue: &b, alpha: &a)
            return (r, g, b, a)
        }
        let fill = components(.secondarySystemFill)
        let base = components(.tertiarySystemBackground)
        let opaque = components(.systemBackground)
        // 先把（可能带 alpha 的）tertiarySystemBackground 合成到 systemBackground 上
        let br = base.0 * base.3 + opaque.0 * (1 - base.3)
        let bg = base.1 * base.3 + opaque.1 * (1 - base.3)
        let bb = base.2 * base.3 + opaque.2 * (1 - base.3)
        return UIColor(
            red: fill.0 * fill.3 + br * (1 - fill.3),
            green: fill.1 * fill.3 + bg * (1 - fill.3),
            blue: fill.2 * fill.3 + bb * (1 - fill.3),
            alpha: 1
        ).cgColor
    }

    /// 过渡期彻底清空 `UILabel` 自身背景（含 `layer.backgroundColor`），把背景完全交给下方独立背衬。
    /// build 24 实测 medium 档系统会同时改写 `UILabel.backgroundColor` 与其 layer，
    /// 只清前者不足以保证背衬不被不透明 label 盖住。
    private func clearChipLabelBackgrounds() {
        for chip in chips {
            guard let label = chipViews[chip.id] else { continue }
            label.backgroundColor = .clear
            label.layer.backgroundColor = UIColor.clear.cgColor
        }
    }

    /// 仅在切档过渡期启用不透明背衬；停用即恢复纯系统语义色，静止观感不变。
    private func setDetentBackdrops(_ enabled: Bool) {
        let traits = traitCollection.userInterfaceStyle != .unspecified
            ? traitCollection
            : (window?.traitCollection ?? UIScreen.main.traitCollection)
        let fill = enabled ? Self.opaqueChipFill(for: traits) : nil
        let selected = enabled ? UIColor.tintColor.resolvedColor(with: traits).cgColor : nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if enabled { clearChipLabelBackgrounds() }
        for chip in chips {
            guard let label = chipViews[chip.id], let backdrop = chipBackdrops[chip.id] else { continue }
            let on = picked.contains(chip.id)
            if enabled, let fill = fill, let selected = selected {
                backdrop.isHidden = false
                backdrop.layer.backgroundColor = on
                    ? selected
                    : (chip.isPunctuation ? UIColor.clear.cgColor : fill)
            } else {
                backdrop.isHidden = true
                backdrop.layer.backgroundColor = nil
                applyStyle(chip)
            }
        }
        CATransaction.commit()
    }

    // MARK: - 布局（词块流式排布）

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        guard width > 1 else { return }
        // 跟手拖拽期间系统会高频触发布局；宽度未变时跳过整屏词块重排，只刷渐隐蒙版，避免掉帧
        if abs(width - layoutWidth) > 0.5 {
            layoutWidth = width
            layoutChips(width: width)
        }
        updateDetentMaskFreeze()
        updateEdgeFade()
    }

    /// 切档/跟手拖动高度插值期间：摘掉 `layer.mask` 离屏合成，并启用不透明词块背衬，
    /// 避开半透明 `secondarySystemFill` 因 sheet 材质插值瞬亮；
    /// 高度停止变化约 0.35s（覆盖系统弹簧余振）后一并恢复 mask 与系统语义色。
    /// 注意：依赖 `BigBangSheetContent.chipBoard` 铺满剩余高度，否则 bounds.height 不随切档变化、这里不会触发。
    private func updateDetentMaskFreeze() {
        let height = bounds.height
        guard height > 1 else { return }
        if lastDetentHeight < 0 {
            lastDetentHeight = height
            return
        }
        guard abs(height - lastDetentHeight) > 0.5 else { return }
        lastDetentHeight = height

        if !isDetentMaskFrozen {
            isDetentMaskFrozen = true
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.mask = nil
            CATransaction.commit()
            setDetentBackdrops(true)
        } else {
            // 切档每一帧都重新压住 label 背景，防止系统材质插值在过渡中途再次改写它
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            clearChipLabelBackgrounds()
            CATransaction.commit()
        }
        maskRestoreWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isDetentMaskFrozen else { return }
            self.isDetentMaskFrozen = false
            self.maskRestoreWorkItem = nil
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.setDetentBackdrops(false)
            self.updateEdgeFade()
            self.layer.mask = self.edgeFadeLayer
            CATransaction.commit()
        }
        maskRestoreWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func layoutChips(width: CGFloat) {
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
            chipBackdrops[chip.id]?.frame = frame
            label?.frame = frame
            x += frame.width + Self.spacing
            rowHeight = max(rowHeight, frame.height)
        }
        chipFrames = frames
        if rowHeight > 0 {
            y += rowHeight
        }
        let contentHeight = max(y + 20, 0)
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
    }

    /// 词块区仅顶部 16pt 柔和渐隐：词块向上滚入「大爆炸 / 复制」导航栏时淡出；
    /// 底部不加任何遮罩，词块自然显示到弹窗底边。
    private func updateEdgeFade() {
        let size = bounds.size
        guard size.height > 1 else { return }
        let height = size.height

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        edgeFadeLayer.frame = bounds
        let topStop = min(Self.topFadeHeight / height, 0.45)
        edgeFadeLayer.locations = [0, NSNumber(value: topStop)]
        CATransaction.commit()
    }

    // MARK: - 手势（v3.1 build 14：可回划取消 / 点按 toggle）

    @objc private func handleSelect(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: self)
        let point = gesture.location(in: contentView)

        switch gesture.state {
        case .began:
            // 先记 anchor：只有起手落在词块上才会走到这里（由 gestureRecognizerShouldBegin 把关），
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

    /// 起手点是否落在词块上（board 坐标系，2pt 容差）；用于手势分工：
    /// 词块起手 → 任意方向划选；空白处起手 → 滚动 / 系统 sheet 原生拖动。
    /// 与 `chipID(at:)` 不同，这里不做 6pt 最近邻扩张，让空白处更容易触发滚动/切档。
    func isOnChip(at pointInBoard: CGPoint) -> Bool {
        let point = CGPoint(x: pointInBoard.x + scrollView.contentOffset.x,
                            y: pointInBoard.y + scrollView.contentOffset.y)
        return chipFrames.values.contains { $0.insetBy(dx: -2, dy: -2).contains(point) }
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
        // select（划选）与 scrollView 的滚动并发；select 一起手就冻结 isScrollEnabled，滚动自然让位。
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
        // 只有 UIPanGestureRecognizer 才有 translation(in:)；先安全转换再还原起手点
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let loc = pan.location(in: self)
        let t = pan.translation(in: self)
        let origin = CGPoint(x: loc.x - t.x, y: loc.y - t.y)

        if gestureRecognizer === selectGesture {
            // 词块起手 → 任意方向（横/纵/斜）都优先进入划选，不再限横向为主
            return isOnChip(at: origin)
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
        view.configure(chips: chips, picked: picked)
    }
}
