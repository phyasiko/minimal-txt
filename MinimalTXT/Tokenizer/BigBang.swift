import Foundation

struct BangChip: Identifiable, Hashable {
    let id: Int
    let text: String
    let isPunctuation: Bool
}

struct BangPayload: Identifiable {
    let id = UUID()
    let chips: [BangChip]
}

enum BangAction {
    case copy(String)
    case insert(String)
}

enum BigBang {
    private static let punctuation: Set<Character> = Set(
        "，。！？；：、（）【】《》〈〉「」『』…—·,.!?;:()[]{}<>\"'“”‘’"
    )
    private static let joinable: Set<Character> = Set(".-_:")

    static func explode(_ text: String) -> [BangChip] {
        let chars = Array(text)
        let count = chars.count
        var chips: [BangChip] = []
        var index = 0

        func push(_ value: String, punctuation isPunct: Bool) {
            guard !value.isEmpty else { return }
            chips.append(BangChip(id: chips.count, text: value, isPunctuation: isPunct))
        }

        while index < count {
            let character = chars[index]

            if character.isWhitespace {
                index += 1
                continue
            }

            if isASCIIAlnum(character) {
                var end = index + 1
                while end < count, isASCIIAlnum(chars[end]) || joinable.contains(chars[end]) {
                    end += 1
                }
                while end > index + 1, joinable.contains(chars[end - 1]) {
                    end -= 1
                }
                push(String(chars[index..<end]), punctuation: false)
                index = end
                continue
            }

            if isCJK(character) {
                var end = index + 1
                while end < count, isCJK(chars[end]) { end += 1 }
                let run = String(chars[index..<end])
                for word in JiebaTokenizer.shared.cut(run) {
                    push(word, punctuation: false)
                }
                index = end
                continue
            }

            if punctuation.contains(character) {
                push(String(character), punctuation: true)
                index += 1
                continue
            }

            // emoji、货币符号等：原样保留
            push(String(character), punctuation: false)
            index += 1
        }

        return chips
    }

    private static func isASCIIAlnum(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber)
    }

    private static func isCJK(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        let value = scalar.value
        return (0x4E00...0x9FFF).contains(value) || (0x3400...0x4DBF).contains(value)
    }
}
