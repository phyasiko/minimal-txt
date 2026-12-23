import Foundation

/// 极简中文分词：词典 + 动态规划找最大概率路径（jieba 的 DAG 算法，去掉 HMM）。
/// 词典来自 jieba dict.txt，按词频裁剪到 15 万条（约 1.8MB），覆盖 99% 的日常用词。
final class JiebaTokenizer {
    static let shared = JiebaTokenizer()

    private var frequency: [String: Int32] = [:]
    private var logTotal: Double = 0
    private var maxLength: Int = 16
    private var isLoaded = false

    private let queue = DispatchQueue(label: "com.phyasiko.minimaltxt.tokenizer", qos: .userInitiated)

    private init() {}

    /// 应用启动时在后台预热，等用户长按「大爆炸」时已经就绪。
    func prepare() {
        queue.async { [weak self] in
            self?.loadIfNeeded()
        }
    }

    func cut(_ text: String) -> [String] {
        queue.sync {
            loadIfNeeded()
            return cutOnQueue(text)
        }
    }

    private func loadIfNeeded() {
        guard !isLoaded else { return }
        guard let url = Bundle.main.url(forResource: "dict", withExtension: "txt"),
              let raw = try? String(contentsOf: url, encoding: .utf8) else {
            return
        }

        var table: [String: Int32] = [:]
        table.reserveCapacity(153_000)
        var total: Double = 0
        var longest = 1

        raw.enumerateLines { line, _ in
            guard let space = line.firstIndex(of: " ") else { return }
            let word = String(line[line.startIndex..<space])
            guard !word.isEmpty else { return }
            guard let value = Int32(line[line.index(after: space)...]) else { return }
            table[word] = value
            total += Double(value)
            if word.count > longest { longest = word.count }
        }

        frequency = table
        logTotal = log(max(total, 1))
        maxLength = longest
        isLoaded = true
    }

    private func cutOnQueue(_ text: String) -> [String] {
        let chars = Array(text)
        let count = chars.count
        guard count > 0 else { return [] }

        var best = [Double](repeating: 0, count: count + 1)
        var next = [Int](repeating: 0, count: count)

        var i = count - 1
        while i >= 0 {
            var top = -Double.greatestFiniteMagnitude
            var tail = i + 1
            let limit = min(count, i + maxLength)

            var j = i + 1
            while j <= limit {
                let word = String(chars[i..<j])
                if let value = frequency[word] {
                    let score = log(Double(value)) - logTotal + best[j]
                    if score > top {
                        top = score
                        tail = j
                    }
                } else if j == i + 1 {
                    let score = -logTotal + best[j]
                    if score > top {
                        top = score
                        tail = j
                    }
                }
                j += 1
            }

            best[i] = top
            next[i] = tail
            i -= 1
        }

        var output: [String] = []
        output.reserveCapacity(count)
        var cursor = 0
        while cursor < count {
            let end = next[cursor]
            output.append(String(chars[cursor..<end]))
            cursor = end
        }
        return output
    }
}
