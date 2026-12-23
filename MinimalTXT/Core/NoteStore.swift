import Foundation
import UIKit
import Combine
import CoreFoundation

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
}

/// 单页文稿：当前页 + 至多一条历史页。
/// 剪贴板收录即整页替换，剪贴板原文照录，不追加、不加时间戳、不加任何装饰。
final class NoteStore: ObservableObject {
    @Published var text: String = "" {
        didSet {
            if text != oldValue { scheduleSave() }
        }
    }
    /// 历史记录：最新的在前，最多保留 3 条（index 0 是上一次的当前页）
    @Published var history: [String] = [] {
        didSet {
            if history != oldValue { scheduleSave() }
        }
    }
    @Published var toast: Toast?
    /// 整页替换后滚回顶部
    @Published var scrollTopToken: Int = 0
    /// 主动插入选词后滚到底部
    @Published var scrollBottomToken: Int = 0

    weak var textView: UITextView?

    private let fileManager = FileManager.default
    private let fileURL: URL
    private let historyURL: URL
    private let snapshotDir: URL
    private let defaults = UserDefaults.standard

    private var pendingSave: DispatchWorkItem?
    private var pendingToast: DispatchWorkItem?

    private static let snapshotFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    /// 旧版追加格式的时间戳行，仅用于一次性迁移
    private static let legacyStampPattern = #"^\d{1,2} / \d{1,2}  \d{2}:\d{2}\n"#

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = docs.appendingPathComponent("clipboard.txt", isDirectory: false)
        historyURL = docs.appendingPathComponent("history.txt", isDirectory: false)
        snapshotDir = docs.appendingPathComponent("Snapshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: snapshotDir, withIntermediateDirectories: true)

        // 先读旧内容，再把它留一份快照；顺序反了会把新内容当成旧版留档。
        let saved = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
        let savedHistoryFile = (try? String(contentsOf: historyURL, encoding: .utf8)) ?? ""
        rotateSnapshot()

        let migrated = Self.migrateIfNeeded(saved)
        text = migrated.current
        // 旧版单条 history.txt 升级为多条历史（新格式存 "\u{1F}" 分隔的多条）
        let loadedHistory = Self.decodeHistoryFile(savedHistoryFile)
        if !loadedHistory.isEmpty {
            history = Array(loadedHistory.prefix(3))
        } else if !migrated.previous.isEmpty {
            history = [migrated.previous]
        }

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
        write(text, to: fileURL)
        write(Self.encodeHistoryFile(history), to: historyURL)
    }

    /// 历史多条存储：用 \u{1F}（不可见分隔符）拼接，避免正文字符串里出现冲突
    private static func encodeHistoryFile(_ items: [String]) -> String {
        items.joined(separator: "\u{1F}")
    }

    private static func decodeHistoryFile(_ raw: String) -> [String] {
        guard !raw.isEmpty else { return [] }
        // 旧格式（单条、无分隔符）也按 1 条读出
        return raw.components(separatedBy: "\u{1F}").filter { !$0.isEmpty }
    }

    private func write(_ content: String, to url: URL) {
        guard let data = content.data(using: .utf8) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// 旧版「时间戳 + 无限追加」→ 新版「当前页 + 一条历史」的一次性迁移。
    private static func migrateIfNeeded(_ saved: String) -> (current: String, previous: String) {
        guard saved.range(of: legacyStampPattern, options: .regularExpression) != nil else {
            return (saved, "")
        }
        let sections = saved.components(separatedBy: "\n\n").compactMap { section -> String? in
            guard let newline = section.firstIndex(of: "\n") else { return nil }
            let body = String(section[section.index(after: newline)...])
            return body.isEmpty ? nil : body
        }
        guard !sections.isEmpty else { return ("", "") }
        let current = sections[sections.count - 1]
        let previous = sections.count >= 2 ? sections[sections.count - 2] : ""
        return (current, previous)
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
        lastChangeCount = current
        guard !raw.isEmpty else { return }
        // 同一段文字若已在当前页，就不再替换（防止 onAppear 与 scenePhase 各触发一次）
        if raw == text { return }
        replaceCurrent(with: raw)
    }

    /// 整页替换：旧当前页压入历史（最多 3 条），新内容原文照录，不加时间戳、不追加。
    private func replaceCurrent(with content: String) {
        let outgoing = text
        text = content
        if !outgoing.isEmpty {
            history.insert(outgoing, at: 0)
            if history.count > 3 { history = Array(history.prefix(3)) }
        }
        scrollTopToken += 1
    }

    /// 把选中的词复制回剪贴板，并同步 changeCount，避免把自己写的内容再收录一次。
    func copyToPasteboard(_ string: String) {
        let pasteboard = UIPasteboard.general
        pasteboard.string = string
        lastChangeCount = pasteboard.changeCount
        showToast("已复制 \(string.count) 个字")
    }

    /// 系统「拷贝 / 剪切」菜单写剪贴板后调用，同样避免下次进前台误收录。
    func syncPasteboardChangeCount() {
        lastChangeCount = UIPasteboard.general.changeCount
    }

    /// 大爆炸选词 → 插入到当前页末尾（用户主动编辑，不走剪贴板收录）。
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
        scrollBottomToken += 1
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
        guard !decoded.isEmpty else { return }
        replaceCurrent(with: decoded)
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
