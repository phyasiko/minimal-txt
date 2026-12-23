import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct RootView: View {
    /// 占位文案的额外上边距：让「粘贴进来…」落在状态栏下方，与正文首行齐平。
    private let safeTopPadding: CGFloat = 54

    // 品牌名统一在 Brand.displayName，改一处即可。

    @ObservedObject var store: NoteStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var inbox = ImportInbox.shared

    /// 大爆炸弹窗（系统原生 sheet）已 present 时持有它，防止重复弹出
    @State private var bangController: BigBangSheetController?
    @State private var isExporting: Bool = false
    @State private var exportContent: ExportDocument?
    /// 等键盘收完再弹文件选择器：键盘工具栏的按钮点下瞬间键盘会开始收，
    /// 这时候立刻 present 系统文件面板可能被系统拒掉（"presentation in progress"）。
    @State private var pendingExport = false

    /// 交互式下拉：首页可被拉下的位移（0 ~ -homeTravel）。
    /// - 0：首页满屏；
    /// - 负值：首页下移，下面历史页被实时露出来；
    /// - -homeTravel：首页完全移出屏幕，历史页满屏。
    @State private var pullOffset: CGFloat = 0

    /// 当前页可下移的最大距离（= 屏幕高度）
    private var homeTravel: CGFloat {
        UIScreen.main.bounds.height > 0 ? UIScreen.main.bounds.height : 800
    }

    /// 首页位移：向下拉为正（露出历史页）；已落到历史页后固定为最大位移（完全移出）。
    private var homeOffset: CGFloat {
        store.isShowingHistory ? homeTravel : min(max(-pullOffset, 0), homeTravel)
    }

    /// 0（首页）→ 1（历史页），随下拉进度平滑变化，给下面的历史页做缩放/变亮的预览层次
    private var pullProgress: CGFloat {
        min(max(homeOffset / homeTravel, 0), 1)
    }

    /// 下面历史页的缩放：1.0 → 0.94（露出顶部时稍微小一点，像系统 sheet 的层次）
    private var historyScale: CGFloat {
        1 - 0.06 * pullProgress
    }

    /// 页面转场动画（与「下拉拉出历史」同一套交互式弹簧，进出对称、看得见）。
    private var pageAnimation: Animation {
        EditorStyle.pageAnimation(reduceMotion: reduceMotion)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(.systemBackground)
                .ignoresSafeArea()

            // 两页叠放（不用 if/else 互斥）：历史页在下、首页在上。
            // 首页往下拉时，首页整体往下走的位移把下面真实的历史页露出来（实时预览），
            // 松手按「拉过一半」吸附到历史页或弹回首页——这就是系统 sheet 的交互式转场。
            ZStack(alignment: .top) {
                // 下层：历史页（常驻。覆盖满屏并随首页位移轻微缩小，露出顶部的圆角层次）
                HistoryPageView(text: store.previousText) {
                    dismissHistory()
                }
                .ignoresSafeArea(.container, edges: [.top, .bottom])
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 16 * pullProgress,
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: 0,
                        topTrailingRadius: 16 * pullProgress,
                        style: .continuous
                    )
                )
                .scaleEffect(reduceMotion ? 1 : historyScale, anchor: .top)
                .opacity(store.isShowingHistory || pullProgress > 0.001 ? 1 : 0)
                // 下拉预览期间只给看，不抢首页的滚动手势；落到历史页后才接管触摸
                .allowsHitTesting(store.isShowingHistory)

                // 上层：当前页。往下拉时整页下移，露出历史页；放到历史页时继续往下移出屏幕。
                EditorView(
                    store: store,
                    onBigBang: { selection in openBigBang(selection) },
                    onSaveToFolder: { beginExport() },
                    onCopyAll: { store.copyToPasteboard(store.text) },
                    onPullChange: { offset in
                        // 只跟踪「首页在上层」时的下拉位移；已经落到历史页后不再跟手
                        if !store.isShowingHistory {
                            pullOffset = min(max(offset, 0), homeTravel)
                        }
                    },
                    onPullEnd: { offset, velocity in
                        settlePull(offset: offset, velocity: velocity)
                    }
                )
                .ignoresSafeArea(.container, edges: [.top, .bottom])
                .overlay(alignment: .topLeading) {
                    if store.text.isEmpty && !store.isShowingHistory {
                        Text("粘贴进来，或者直接开始写")
                            .font(.system(size: EditorStyle.fontSize))
                            .foregroundStyle(Color(.tertiaryLabel))
                            .padding(.leading, EditorStyle.insetLeft)
                            .padding(.top, EditorStyle.insetTop + safeTopPadding)
                            .allowsHitTesting(false)
                    }
                }
                .background(Color(.systemBackground))
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 16 * (1 - pullProgress),
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: 0,
                        topTrailingRadius: 16 * (1 - pullProgress),
                        style: .continuous
                    )
                )
                .offset(y: reduceMotion ? 0 : homeOffset)
                .shadow(color: .black.opacity(0.18 * (1 - pullProgress)), radius: 16 * (1 - pullProgress), y: 2)
                .allowsHitTesting(!store.isShowingHistory)
            }
            .animation(pageAnimation, value: store.isShowingHistory)
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toast {
                ToastView(message: toast.message)
                    .padding(.bottom, 20)
                    .transition(
                        reduceMotion
                            ? AnyTransition.opacity
                            : AnyTransition.move(edge: .bottom)
                                .combined(with: .opacity)
                                .combined(with: .scale(scale: 0.94, anchor: .bottom))
                    )
            }
        }
        .animation(reduceMotion ? Animation.easeInOut(duration: 0.20) : .easeOut(duration: 0.22), value: store.toast)
        .fileExporter(
            isPresented: $isExporting,
            document: exportContent,
            contentTypes: [.utf8PlainText],
            defaultFilename: "落纸.txt"
        ) { result in
            switch result {
            case .success(let url):
                store.showToast("已保存到「\(url.lastPathComponent)」")
            case .failure:
                store.showToast("保存失败")
            }
            exportContent = nil
        } onCancellation: {
            // 用户取消：静默，不弹提示（HIG：取消不应被视为错误）
            exportContent = nil
        }
        // 默认打开本 App 的「文稿」目录（即沙盒 Documents，用户可在文件 App 里看到），
        // 再自己往上选文件夹；iOS 17+ 才有这个修饰符，正好对上部署目标。
        .fileDialogDefaultDirectory(Self.documentsDirectory)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                store.captureClipboardIfNeeded()
                store.consumePendingImport()
            case .inactive:
                store.commitComposition()
            case .background:
                store.flush()
            @unknown default:
                break
            }
        }
        .onChange(of: inbox.url) { _, _ in
            store.consumePendingImport()
        }
        .onChange(of: isExporting) { _, presenting in
            if !presenting, pendingExport {
                presentExport()
            }
        }
        .onAppear {
            store.captureClipboardIfNeeded()
        }
    }

    /// `fileDialogDefaultDirectory(_:)` 的入参是 `URL?`（iOS 17 起）：
    /// `urls(for:in:).first` 返回的是 `URL?`，直接传会让类型推断落在可选上；
    /// 这里显式给一个确定存在的 `URL`（取不到就退回文档目录根，同样非可选）。
    private static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
    }

    // MARK: - 大爆炸

    /// 大爆炸永远炸「当前页全文」（用户要求：不承接选中的一段）。
    /// 参数保留但忽略，只为兼容菜单调用的签名。
    private func openBigBang(_ selection: String) {
        _ = selection
        // 打开前取消选区并收起键盘：页面干净（不留蓝色高亮），键盘也不会盖住面板
        if let tv = store.textView {
            let caret = tv.selectedRange.location
            tv.resignFirstResponder()
            tv.selectedRange = NSRange(location: caret, length: 0)
        }
        let clipped = String(store.text.prefix(1500))
        let chips = BigBang.explode(clipped)
        guard !chips.isEmpty else { return }
        presentBigBang(chips: chips)
    }

    /// 用系统原生 sheet（`UISheetPresentationController`）弹出大爆炸：
    /// 跟手拖动、惯性、吸附、圆角、grabber、背景缩放变暗都由系统实现。
    private func presentBigBang(chips: [BangChip]) {
        guard bangController == nil, let host = topViewController() else { return }
        let controller = BigBangSheetController(chips: chips)
        // 用控制器自身作为 sheet 代理（NSObject 子类，可遵守类协议），不需额外包装对象
        // RootView 是 struct，不能 [weak self]：直接持有 store（类）即可，控制器的回调只活到弹窗关闭
        controller.onCopyDone = { value in
            store.copyToPasteboard(value)
        }
        controller.onDismissed = { [weak controller] in
            guard let controller else { return }
            // 捕获当前 body 求值时的 self 副本；@State 的底层存储是引用类型，
            // 在异步回调里写 @State 仍能生效（DispatchQueue.main 下最快路径）。
            if bangController === controller { bangController = nil }
        }
        controller.presentationController?.delegate = controller
        bangController = controller
        host.present(controller, animated: true)
    }

    /// 当前最上层的可 present 控制器（大爆炸可能从编辑页或历史页弹出）
    private func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        guard let root = window?.rootViewController else { return nil }
        var top = root
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }

    /// 从历史页返回首页的唯一入口（上拉松手 / 轻点）：震一下 + 弹簧回弹。
    /// 震动只在这里给一次，手势侧不再单独震，避免一次切换震两下。
    private func dismissHistory() {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : EditorStyle.pageSpring) {
            store.isShowingHistory = false
            pullOffset = 0
        }
    }

    /// 松手结算：拉过一半或带足够往下速度 → 落到历史页；否则弹回首页。
    /// 跟系统「向下拉 sheet」一致：松手时按「进度 + 速度」做决定，而不是固定阈值。
    private func settlePull(offset: CGFloat, velocity: CGFloat) {
        let progress = min(max(offset / homeTravel, 0), 1)
        let shouldOpen = progress >= 0.4 || velocity > 700
        let animation: Animation = reduceMotion
            ? .easeInOut(duration: 0.15)
            : EditorStyle.pageSpring

        if shouldOpen {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            withAnimation(animation) {
                pullOffset = -homeTravel
                store.isShowingHistory = true
            }
        } else {
            withAnimation(animation) {
                pullOffset = 0
            }
        }
    }

    /// 弹窗被系统手势下滑关闭时（或外部调用 dismiss）同步清理状态
    private func clearBigBang() {
        bangController = nil
    }

    // MARK: - 保存到文件（系统原生 fileExporter）

    private func beginExport() {
        if let tv = store.textView, tv.isFirstResponder {
            store.textView?.resignFirstResponder()
            pendingExport = true
            return
        }
        presentExport()
    }

    private func presentExport() {
        pendingExport = false
        guard exportContent == nil, !isExporting else { return }
        exportContent = ExportDocument(text: store.text)
        isExporting = true
    }
}


/// 供 `fileExporter` 导出的内存文稿：把当前页原文写入 .txt。
///
/// 用 `FileDocument`（iOS 14+）而不是 iOS 27 才有的 `WritableDocument`：
/// 工程部署目标仍是 iOS 17.0（SDK 里没有 iOS 27 的协议），用了会在 Archive 直接失败。
/// 想要 iOS 26 的 FileDocument 新写法也可以，但不必为此抬高部署目标。
struct ExportDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.utf8PlainText]
    static let writableContentTypes: [UTType] = [.utf8PlainText]

    let text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        let data = configuration.file.regularFileContents ?? Data()
        self.text = String(decoding: data, as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

// MARK: - 历史页

/// 历史页：只读、仅一条历史内容。
/// 返回方式与「首页下拉拉出历史」对称：滚到顶部后继续下拉（过冲）超过阈值即返回当前页。
/// 用 UIScrollView 承载（而非 SwiftUI ScrollView + DragGesture），因为过冲量
/// （`contentOffset.y + adjustedContentInset.top` 的负值）只有 UIScrollView 能精确给出；
/// 上一版用 SwiftUI DragGesture 猜 translation，方向判错、长文误触、松手时机也不准。
private struct HistoryPageView: View {
    let text: String
    let onDismiss: () -> Void

    var body: some View {
        HistoryScrollView(text: text, onDismiss: onDismiss)
            .background(Color(.systemBackground))
    }
}

private struct HistoryScrollView: UIViewRepresentable {
    let text: String
    let onDismiss: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onDismiss: onDismiss)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = SoftEdgeTextView()
        textView.isEditable = false
        textView.isSelectable = false
        textView.backgroundColor = .clear
        textView.textColor = .label
        textView.font = EditorStyle.font
        textView.text = text
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
        textView.showsVerticalScrollIndicator = false
        textView.contentInsetAdjustmentBehavior = .never
        textView.textContainerInset = EditorStyle.textInsets
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainer.widthTracksTextView = true
        textView.delegate = context.coordinator
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.onDismiss = onDismiss
        if textView.text != text {
            textView.text = text
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var onDismiss: () -> Void
        /// 尾部过冲阈值：与首页「到顶下拉」的 90pt 镜像（约手指拉 2.9cm）
        private let pullThreshold: CGFloat = 90
        private let lightFeedback = UIImpactFeedbackGenerator(style: .light)
        private var didGiveFeedback = false

        init(onDismiss: @escaping () -> Void) {
            self.onDismiss = onDismiss
        }

        /// 尾部过冲量 = 继续往上拉、把内容顶到可视区底边之下的距离。
        /// 只有「已滚到底 + 继续上拉」才 > 0；长文正常向上滚动时恒为负，不会误触。
        private func bottomOverscroll(in scrollView: UIScrollView) -> CGFloat {
            let contentBottom = scrollView.contentSize.height + scrollView.adjustedContentInset.bottom
            let visibleBottom = scrollView.contentOffset.y + scrollView.bounds.height
            return visibleBottom - contentBottom
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            didGiveFeedback = false
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if !didGiveFeedback && bottomOverscroll(in: scrollView) >= pullThreshold * 0.5 {
                didGiveFeedback = true
                lightFeedback.prepare()
                lightFeedback.impactOccurred()
            }
        }

        /// 松手时尾部过冲仍 ≥ 阈值才返回；往回（向下）拖则不触发。
        /// 震动由 RootView.dismissHistory 统一给一次，这里不重复震。
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            guard bottomOverscroll(in: scrollView) >= pullThreshold else {
                didGiveFeedback = false
                return
            }
            didGiveFeedback = false
            onDismiss()
        }
    }
}
