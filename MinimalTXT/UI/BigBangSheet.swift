import SwiftUI
import UIKit

struct BigBangSheet: View {
    let payload: BangPayload
    let onAction: (BangAction) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<Int> = []

    private var selectedText: String {
        payload.chips
            .filter { picked.contains($0.id) }
            .map(\.text)
            .joined()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header

            ScrollView {
                FlowLayout(spacing: 6, lineSpacing: 7) {
                    ForEach(payload.chips) { chip in
                        chipView(chip)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 2)
                .padding(.bottom, 20)
            }

            footer
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("大爆炸")
                .font(.system(size: 20, weight: .semibold))
            Spacer()
            Text("\(payload.chips.count) 个词")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 22)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    private func chipView(_ chip: BangChip) -> some View {
        let isPicked = picked.contains(chip.id)
        let fontSize: CGFloat = chip.isPunctuation ? 15 : 15
        let horizontal: CGFloat = chip.isPunctuation ? 5 : 10

        return Text(chip.text)
            .font(.system(size: fontSize))
            .foregroundStyle(
                isPicked ? Color.white : (chip.isPunctuation ? Color.secondary : Color.primary)
            )
            .padding(.horizontal, horizontal)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        isPicked
                            ? Color.accentColor
                            : (chip.isPunctuation ? Color.clear : Color(.secondarySystemFill))
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .onTapGesture {
                if isPicked {
                    picked.remove(chip.id)
                } else {
                    picked.insert(chip.id)
                }
            }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text(picked.isEmpty ? "点词即可选" : "已选 \(picked.count) 个")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)

            Spacer()

            Button {
                onAction(.insert(selectedText))
                dismiss()
            } label: {
                Text("插入")
                    .font(.system(size: 15, weight: .medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .disabled(picked.isEmpty)

            Button {
                onAction(.copy(selectedText))
                dismiss()
            } label: {
                Text(picked.isEmpty ? "复制" : "复制 \(picked.count) 个词")
                    .font(.system(size: 15, weight: .medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .disabled(picked.isEmpty)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 14)
    }
}
