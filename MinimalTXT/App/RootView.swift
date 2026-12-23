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

    @State private var bangPayload: BangPayload?
    @State private var isExporting: Bool = false
    @State private var exportContent: ExportDocument?
    /// 等键盘收完再弹文件选择器：键盘工具栏的按钮点下瞬间键盘会开始收，
    /// 这时候立刻 present 系统文件面板可能被系统拒掉（"presentation in progress"）。
    @State private var pendingExport = false

    /// 页面转场动画（与「下拉拉出历史」同一套交互式弹簧，进出对称、看得见）。
    private var pageAnimation: Animation {
        EditorStyle.pageAnimation(reduceMotion: reduceMotion)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(.systemBackground)
                .ignoresSafeArea()

            Group {
                if store.isShowingHistory {
                    HistoryPageView(text: store.previousText) {
                        dismissHistory()
                    }
                    // 铺满整屏（状态栏/底部横条之下），靠渐隐蒙版柔和收边，不再被安全区硬切
                    .ignoresSafeArea(.container, edges: [.top, .bottom])
                    // 从下方顶入（与「往下拉出历史」的手势方向一致，HIG Motion 要求转场方向匹配手势）
                    .transition(
                        reduceMotion
                            ? AnyTransition.opacity
                            : AnyTransition.move(edge: .bottom)
                                .combined(with: .opacity)
                                .combined(with: .scale(scale: 0.94, anchor: .bottom))
                    )
                } else {
                    EditorView(
                        store: store,
                        onBigBang: { selection in openBigBang(selection) },
                        onSaveToFolder: { beginExport() },
                        onCopyAll: { store.copyToPasteboard(store.text) }
                    )
                    .ignoresSafeArea(.container, edges: [.top, .bottom])
                    // 历史页顶入时，首页向上让位
                    .transition(
                        reduceMotion
                            ? AnyTransition.opacity
                            : AnyTransition.move(edge: .top)
                                .combined(with: .opacity)
                                .combined(with: .scale(scale: 0.94, anchor: .top))
                    )

                    if store.text.isEmpty {
                        Text("粘贴进来，或者直接开始写")
                            .font(.system(size: EditorStyle.fontSize))
                            .foregroundStyle(Color(.tertiaryLabel))
                            .padding(.leading, EditorStyle.insetLeft)
                            .padding(.top, EditorStyle.insetTop + safeTopPadding)
                            .allowsHitTesting(false)
                    }
                }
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
        // 大爆炸：自定义底部面板（不用系统 sheet）。
        // 系统 sheet 在内容任意位置拖动都会触发升降/下滑，误触严重；
        // 这里只让顶部横条响应拖动，内容区只负责滚动与点选词块。
        // 用 ZStack 顶层铺满，不让面板跟着安全区缩进（要盖到屏幕底边与顶部圆角）。
        .overlay {
            ZStack {
                if let payload = bangPayload {
                    BigBangOverlay(
                        payload: payload,
                        onAction: { action in handleBangAction(action) },
                        onClose: { closeBigBang() }
                    )
                    .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
            .animation(reduceMotion ? .easeInOut(duration: 0.15) : .easeOut(duration: 0.22), value: bangPayload != nil)
        }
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
        withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : .easeOut(duration: 0.22)) {
            bangPayload = BangPayload(chips: chips)
        }
    }

    /// 从历史页返回首页的唯一入口（上拉松手 / 轻点）：震一下 + 弹簧转场一并触发。
    /// 震动只在这里给一次，手势侧不再单独震，避免一次切换震两下。
    private func dismissHistory() {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        withAnimation(pageAnimation) {
            store.isShowingHistory = false
        }
    }

    private func closeBigBang() {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : .easeIn(duration: 0.18)) {
            bangPayload = nil
        }
    }

    private func handleBangAction(_ action: BangAction) {
        switch action {
        case .copy(let value):
            store.copyToPasteboard(value)
        case .insert(let value):
            store.insertInline(value)
        }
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
