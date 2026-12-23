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

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(.systemBackground)
                .ignoresSafeArea()

            EditorView(
                store: store,
                onBigBang: { selection in openBigBang(selection) },
                onSaveToFolder: { beginExport() },
                onCopyAll: { store.copyToPasteboard(store.text) }
            )
            // 铺满整屏（状态栏/底部横条之下），靠 SoftEdgeTextView 的渐隐蒙版柔和收边
            .ignoresSafeArea(.container, edges: [.top, .bottom])

            if store.text.isEmpty {
                Text("粘贴进来，或者直接开始写")
                    .font(.system(size: EditorStyle.fontSize))
                    .foregroundStyle(Color(.tertiaryLabel))
                    .padding(.leading, EditorStyle.insetLeft)
                    .padding(.top, EditorStyle.insetTop + safeTopPadding)
                    .allowsHitTesting(false)
            }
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
        // RootView 是 struct，不能 [weak self]：直接捕获 store（类）；控制器用 weak 防循环
        controller.onCopyDone = { value in
            store.copyToPasteboard(value)
        }
        controller.onKeyboardLock = { locked in
            store.isKeyboardLocked = locked
        }
        controller.onDismissed = { [weak controller] in
            guard let controller else { return }
            if bangController === controller { bangController = nil }
        }
        bangController = controller
        host.present(controller, animated: true)
    }

    /// 当前最上层的可 present 控制器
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
