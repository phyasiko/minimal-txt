import SwiftUI
import UIKit

/// 键盘上方工具栏的动作集合（闭包在 UIKit 侧注入，避免把 store 传进键盘宿主）。
struct KeyboardBarActions {
    let copy: () -> Void
    let bigBang: () -> Void
    let save: () -> Void
}

/// 键盘上方三枚胶囊按钮：复制当前页全部文本 / 大爆炸（炸全部）/ 保存文件。
///
/// 视觉对齐系统键盘（iOS 26 Liquid Glass）：
/// - iOS 26 用 `.glassEffect` 做胶囊，和键盘按键、系统工具栏同一套材质语言；
/// - 更低版本退回系统材质 `ultraThinMaterial` + `secondarySystemFill` 胶囊；
/// - 每枚 44pt 高、等宽三分、图标 + 文案，深色模式自动适配。
struct KeyboardBarView: View {
    let actions: KeyboardBarActions

    var body: some View {
        HStack(spacing: 8) {
            capsule(title: "复制", systemImage: "doc.on.doc", action: actions.copy)
            capsule(title: "大爆炸", systemImage: "sparkles", action: actions.bigBang)
            capsule(title: "保存文件", systemImage: "square.and.arrow.down", action: actions.save)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func capsule(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        if #available(iOS 26.0, *) {
            Button(action: action) {
                label(title: title, systemImage: systemImage)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .accessibilityLabel(title)
        } else {
            Button(action: action) {
                label(title: title, systemImage: systemImage)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color(.secondarySystemFill))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
        }
    }

    private func label(title: String, systemImage: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(.primary)
    }
}
