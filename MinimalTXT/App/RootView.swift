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
    @ObservedObject private var folderSaver = FolderSaver.shared

    @State private var bangPayload: BangPayload?
    @State private var showFolderPicker = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(.systemBackground)
                .ignoresSafeArea()

            if store.isShowingHistory {
                HistoryPageView(text: store.previousText) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(EditorStyle.pageAnimation(reduceMotion: reduceMotion)) {
                        store.isShowingHistory = false
                    }
                }
                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.move(edge: .top))
            } else {
                EditorView(
                    store: store,
                    onBigBang: { selection in openBigBang(selection) },
                    onSaveToFolder: { saveToFolder() }
                )
                .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.move(edge: .bottom))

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
        .overlay(alignment: .bottom) {
            if let toast = store.toast {
                ToastView(message: toast.message)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $bangPayload) { payload in
            BigBangSheet(payload: payload) { action in
                handleBangAction(action)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(.ultraThinMaterial)
        }
        .fileImporter(
            isPresented: $showFolderPicker,
            allowedContentTypes: [.folder]
        ) { result in
            handleFolderResult(result)
        }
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
        .onAppear {
            store.captureClipboardIfNeeded()
        }
    }

    // MARK: - 大爆炸

    private func openBigBang(_ selection: String) {
        let chosen = selection.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = chosen.isEmpty ? store.text : chosen
        let clipped = String(source.prefix(1500))
        let chips = BigBang.explode(clipped)
        guard !chips.isEmpty else { return }
        bangPayload = BangPayload(chips: chips)
    }

    private func handleBangAction(_ action: BangAction) {
        switch action {
        case .copy(let value):
            store.copyToPasteboard(value)
        case .insert(let value):
            store.insertInline(value)
        }
    }

    // MARK: - 存到文件夹

    private func saveToFolder() {
        if folderSaver.write(store.text) {
            store.showToast("已保存到「\(folderSaver.folderName ?? "文件夹")」")
        } else {
            // 没授权过、或授权失效：走系统选择器选一次
            showFolderPicker = true
        }
    }

    private func handleFolderResult(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        guard folderSaver.adopt(url) else { return }
        _ = folderSaver.write(store.text)
        store.showToast("已保存到「\(folderSaver.folderName ?? url.lastPathComponent)」")
    }
}

/// 历史页：只读、仅一条历史内容；上滑返回当前页。
private struct HistoryPageView: View {
    let text: String
    let onDismiss: () -> Void

    var body: some View {
        ScrollView {
            Text(text)
                .font(.system(size: EditorStyle.fontSize))
                .foregroundStyle(Color(.label))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, EditorStyle.insetLeft)
                .padding(.trailing, EditorStyle.insetRight)
                .padding(.top, EditorStyle.insetTop + 54)
                .padding(.bottom, EditorStyle.insetBottom)
                .textSelection(.disabled)
        }
        .background(Color(.systemBackground))
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    if value.translation.height < -50 {
                        onDismiss()
                    }
                }
        )
    }
}
