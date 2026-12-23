import Foundation
import UIKit
import Combine
import CoreFoundation

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
}

/// 一份常驻草稿：正文、落盘、快照、剪贴板收录都在这里。
final class NoteStore: ObservableObject {
    @Published var text: String = "" {
        didSet {
            if text != oldValue { scheduleSave() }
        }
    }
    @Published var toast: Toast?
    @Published var scrollToken: Int = 0

    weak var textView: UITextView?

    private let fileManager = FileManager.default
    private let fileURL: URL
    private let snapshotDir: URL
    private let defaults = UserDefaults.standard

    private var pendingSave: DispatchWorkItem?
    private var pendingToast: DispatchWorkItem?

    private static let stampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M / d  HH:mm"
        return formatter
    }()

    private static let snapshotFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = docs.appendingPathComponent("clipboard.txt", isDirectory: false)
        snapshotDir = docs.appendingPathComponent("Snapshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: snapshotDir, withIntermediateDirectories: true)

        // 先读旧内容，再把它留一份快照；顺序反了会把新内容当成旧版留档。
        let saved = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
        rotateSnapshot()
        text = saved

        JiebaTokenizer.shared.prepare()
    }

    // MARK: - 落盘

    func scheduleSave() {
        pendingSave?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.saveNow()
        }
        pendingSave = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    /// 切后台、失焦前调用：立即写，不防抖。
    func flush() {
        pendingSave?.cancel()
        pendingSave = nil
        saveNow()
        FolderSaver.shared.mirrorIfPossible(text)
    }

    func saveNow() {
        guard let data = text.data(using: .utf8) else { return }
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // 写入失败时保留内存内容，下一次编辑会重试
        }
    }

    // MARK: - 快照（每次启动留一版，滚动保留 20 份）

    private func rotateSnapshot() {
        guard let data = try? Data(contentsOf: fileURL), !data.isEmpty else { return }
        let name = "snap-\(Self.snapshotFormatter.string(from: Date())).txt"
        try? data.write(to: snapshotDir.appendingPathComponent(name))

        guard let items = try? fileManager.contentsOfDirectory(at: snapshotDir, includingPropertiesForKeys: nil) else { return }
        let snaps = items
            .filter { $0.lastPathComponent.hasPrefix("snap-") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        if snaps.count > 20 {
            for url in snaps.prefix(snaps.count - 20) {
                try? fileManager.removeItem(at: url)
            }
        }
    }

    // MARK: - 剪贴板

    private var lastChangeCount: Int {
        get { defaults.object(forKey: "lastChangeCount") as? Int ?? -1 }
        set { defaults.set(newValue, forKey: "lastChangeCount") }
    }

    /// 进入前台时调用。changeCount 没变就什么都不做。
    /// 注意：只有「用户复制了新东西」changeCount 才会变，
    /// 自己写剪贴板（copyToPasteboard）时会把 lastChangeCount 同步到同一个值，所以不会自收。
    func captureClipboardIfNeeded() {
        let pasteboard = UIPasteboard.general
        let current = pasteboard.changeCount
        // 这里必须读内存里的 lastChangeCount 即时判断，
        // 不能在中间插入任何可能触发重入的调用。
        if current == lastChangeCount { return }

        guard pasteboard.hasStrings, let raw = pasteboard.string else {
            lastChangeCount = current
            return
        }

        let content = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        lastChangeCount = current
        guard !content.isEmpty else { return }
        // 同一段文字若已经在正文尾部，就不再追加（防止 onAppear 与 scenePhase 各触发一次）
        if let last = lastSectionText(), last == content { return }
        appendSection(content)
    }

    /// 取正文最后一段的正文部分（不含时间戳行），用于重复收录判断。
    private func lastSectionText() -> String? {
        guard !text.isEmpty else { return nil }
        let parts = text.components(separatedBy: "\n\n")
        guard let tail = parts.last else { return nil }
        // 段落形如 "M / d  HH:mm\n内容"
        guard let newline = tail.firstIndex(of: "\n") else { return tail }
        return String(tail[tail.index(after: newline)...])
    }

    private func appendSection(_ content: String) {
        let stamp = Self.stampFormatter.string(from: Date())
        if text.isEmpty {
            text = "\(stamp)\n\(content)"
        } else if text.hasSuffix("\n") {
            text += "\n\(stamp)\n\(content)"
        } else {
            text += "\n\n\(stamp)\n\(content)"
        }
        scrollToken += 1
        scheduleSave()
    }

    /// 把选中的词复制回剪贴板，并同步 changeCount，避免把自己写的内容再收录一次。
    func copyToPasteboard(_ string: String) {
        let pasteboard = UIPasteboard.general
        pasteboard.string = string
        lastChangeCount = pasteboard.changeCount
        showToast("已复制 \(string.count) 个字")
    }

    /// 大爆炸选词 → 插入到正文末尾。
    func insertInline(_ string: String) {
        let piece = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !piece.isEmpty else { return }
        if text.isEmpty {
            text = piece
        } else if text.hasSuffix("\n") {
            text += piece
        } else {
            text += "\n" + piece
        }
        scrollToken += 1
    }

    func showToast(_ message: String) {
        pendingToast?.cancel()
        toast = Toast(message: message)
        let work = DispatchWorkItem { [weak self] in
            self?.toast = nil
        }
        pendingToast = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: work)
    }

    // MARK: - 从文件 App / 分享进来的 TXT

    func consumePendingImport() {
        guard let url = ImportInbox.shared.url else { return }
        ImportInbox.shared.url = nil

        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else { return }
        guard let decoded = Self.decodeText(data) else { return }
        let content = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        appendSection(content)
    }

    private static func decodeText(_ data: Data) -> String? {
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        // 国内 .txt 常见 GB18030 / GBK
        let gb18030 = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
            )
        )
        return String(data: data, encoding: gb18030)
    }

    /// 收起键盘，让输入法的组合态先提交。切后台前调用。
    func commitComposition() {
        textView?.resignFirstResponder()
    }
}
