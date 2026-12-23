import Foundation
import UIKit
import Combine
import CoreFoundation

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
}

/// 单页文稿：界面只保留首页，剪贴板收录即整页替换，原文照录，不追加、不加时间戳。
/// 被替换掉的旧页面按时间写成 TXT 文件存进 App 自己的文件夹（Documents），
/// 最多保留 10 条，超过自动删除最旧的。
final class NoteStore: ObservableObject {
    @Published var text: String = "" {
        didSet {
            if text != oldValue { scheduleSave() }
        }
    }
    @Published var toast: Toast?
    /// 整页替换后滚回顶部
    @Published var scrollTopToken: Int = 0
    /// 主动插入选词后滚到底部
    @Published var scrollBottomToken: Int = 0

    weak var textView: UITextView?

    /// 大爆炸弹窗展示期间锁住正文键盘：编辑器不可编辑、不可选字，点击正文也不会成为第一响应者。
    @Published var isKeyboardLocked: Bool = false

    private let fileManager = FileManager.default
    private let docsDir: URL
    private let fileURL: URL
    private let defaults = UserDefaults.standard

    private var pendingSave: DispatchWorkItem?
    private var pendingToast: DispatchWorkItem?

    /// 历史记录最多保留 10 条 TXT
    private static let maxHistoryCount = 10
    /// App 文件夹里历史 TXT 的文件名前缀
    private static let historyFilePrefix = "历史-"
    /// 已废弃的旧版历史文件（\u{1F} 分隔的多条），启动时迁移后删除
    private static let legacyHistoryName = "history.txt"
    /// 已废弃的启动快照目录，启动时清理
    private static let legacySnapshotDirName = "Snapshots"

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    /// 旧版追加格式的时间戳行，仅用于一次性迁移
    private static let legacyStampPattern = #"^\d{1,2} / \d{1,2}  \d{2}:\d{2}\n"#

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        docsDir = docs
        fileURL = docs.appendingPathComponent("clipboard.txt", isDirectory: false)

        let saved = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
        let migrated = Self.migrateIfNeeded(saved)
        text = migrated.current

        // 旧版 history.txt 迁移为 App 文件夹里的历史 TXT（最多 10 条），然后清掉旧文件
        migrateLegacyHistoryFile(legacyPrevious: migrated.previous)
        // 旧版启动快照（Snapshots/）已被历史 TXT 取代，清理掉避免占着 App 文件夹
        let legacySnapshots = docs.appendingPathComponent(Self.legacySnapshotDirName, isDirectory: true)
        if fileManager.fileExists(atPath: legacySnapshots.path) {
            try? fileManager.removeItem(at: legacySnapshots)
        }

        JiebaTokenizer.shared.prepare()
    }

    // MARK: - 落盘（当前页）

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
    }

    private func write(_ content: String, to url: URL) {
        guard let data = content.data(using: .utf8) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// 旧版「时间戳 + 无限追加」→ 新版「当前页」的一次性迁移。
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

    // MARK: - 历史记录：App 文件夹里的 TXT（最多 10 条）

    /// 把被替换掉的旧页面存成一条历史 TXT（文件名带时间戳）。
    private func archiveHistory(_ content: String) {
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        writeHistoryFile(content, date: Date())
        trimHistoryFiles()
    }

    /// 写一条历史 TXT；同一秒内重复写入时自动加序号避免覆盖。
    private func writeHistoryFile(_ content: String, date: Date) {
        let base = Self.historyFilePrefix + Self.timestampFormatter.string(from: date)
        var target = docsDir.appendingPathComponent(base + ".txt", isDirectory: false)
        var suffix = 1
        while fileManager.fileExists(atPath: target.path) {
            // 用下划线分隔：ASCII 里 '.' < '_'，同名基础文件排在带序号的新文件之前，
            // 按文件名排序删最旧时不会把新文件当旧文件删掉
            target = docsDir.appendingPathComponent("\(base)_\(suffix).txt", isDirectory: false)
            suffix += 1
        }
        write(content, to: target)
    }

    /// 只保留最新的 10 条历史 TXT，超过就删最旧的（文件名带时间戳，按名字排序即按时间排序）。
    private func trimHistoryFiles() {
        let items = (try? fileManager.contentsOfDirectory(
            at: docsDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        let files = items
            .filter {
                $0.lastPathComponent.hasPrefix(Self.historyFilePrefix)
                    && $0.pathExtension.lowercased() == "txt"
            }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard files.count > Self.maxHistoryCount else { return }
        for url in files.prefix(files.count - Self.maxHistoryCount) {
            try? fileManager.removeItem(at: url)
        }
    }

    /// 迁移旧版 history.txt（\u{1F} 分隔的多条，最新在前）为历史 TXT，然后删除旧文件。
    private func migrateLegacyHistoryFile(legacyPrevious: String) {
        let legacyURL = docsDir.appendingPathComponent(Self.legacyHistoryName, isDirectory: false)
        var entries: [String] = []
        if let raw = try? String(contentsOf: legacyURL, encoding: .utf8), !raw.isEmpty {
            entries = raw.components(separatedBy: "\u{1F}").filter { !$0.isEmpty }
            try? fileManager.removeItem(at: legacyURL)
        }
        if entries.isEmpty, !legacyPrevious.isEmpty {
            entries = [legacyPrevious]
        }
        guard !entries.isEmpty else { return }

        // 旧文件最新在前；写成文件时从旧到新排时间，保证最新的一条最后写入、排序也最新
        let selected = Array(entries.prefix(Self.maxHistoryCount)).reversed()
        let now = Date()
        for (index, entry) in selected.enumerated() {
            let offset = TimeInterval(-60 * (selected.count - index))
            writeHistoryFile(entry, date: now.addingTimeInterval(offset))
        }
        trimHistoryFiles()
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

    /// 整页替换：旧当前页写成历史 TXT（最多 10 条），新内容原文照录，不加时间戳、不追加。
    private func replaceCurrent(with content: String) {
        let outgoing = text
        text = content
        if !outgoing.isEmpty, outgoing != content {
            archiveHistory(outgoing)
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
