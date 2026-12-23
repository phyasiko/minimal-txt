import SwiftUI
import UIKit

struct BigBangSheet: View {
    let payload: BangPayload
    let onAction: (BangAction) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
                .padding(.bottom, 22)
            }
        }
    }

    /// 只有一行：左边「大爆炸」，右上角「复制」。选中词块后才亮。
    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("大爆炸")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)

            Spacer()

            Button {
                onAction(.copy(selectedText))
                dismiss()
            } label: {
                Text("复制")
                    .font(.system(size: 15, weight: .medium))
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
            }
            .disabled(picked.isEmpty)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: picked.count)
        }
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private func chipView(_ chip: BangChip) -> some View {
        let isPicked = picked.contains(chip.id)
        let horizontal: CGFloat = chip.isPunctuation ? 5 : 10

        return Text(chip.text)
            .font(.system(size: 15))
            .foregroundStyle(
                isPicked ? Color.white : (chip.isPunctuation ? Color.secondary : Color.primary)
            )
            .padding(.horizontal, horizontal)
            .padding(.vertical, 6)
            // Apple HIG：触控目标不小于 44×44pt
            .frame(minHeight: 44)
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
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(chip.text)
            .accessibilityValue(isPicked ? "已选中" : "未选中")
    }
}
