import SwiftUI
import UIKit

/// 大爆炸底部面板。
///
/// 不用系统 `.sheet`：系统 sheet 在内容任意位置上下拖动都会升降/下滑，选词时极易误触。
/// 这里只让顶部「横条」响应拖动：上拉展开、下拉收起、拉过阈值关闭；
/// 内容区只负责滚动和点选词块，拖它不会移动面板。
struct BigBangOverlay: View {
    let payload: BangPayload
    let onAction: (BangAction) -> Void
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: Set<Int> = []
    @State private var isExpanded = false
    @State private var dragTranslation: CGFloat = 0
    @State private var scrollOffset: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    @State private var indicatorVisible = false
    @State private var hideIndicatorTask: Task<Void, Never>?

    private var selectedText: String {
        payload.chips
            .filter { picked.contains($0.id) }
            .map(\.text)
            .joined()
    }

    var body: some View {
        GeometryReader { proxy in
            let screenHeight = proxy.size.height
            let insets = proxy.safeAreaInsets
            let fallbackBottom: CGFloat = insets.bottom > 0 ? insets.bottom : 34
            let mediumHeight = screenHeight * 0.52
            let largeHeight = screenHeight * 0.90
            // 高度只在松手时切换（detent 语义）；拖动期间用 offset 平移，绝不每帧改 height，
            // 否则 GeometryReader + frame 反复刷新会形成布局反馈，面板上下抖动。
            let restHeight = isExpanded ? largeHeight : mediumHeight

            ZStack(alignment: .bottom) {
                // 变暗背景：点空白处收起
                Color.black
                    .opacity(0.22 * (1 - min(max(dragTranslation, 0) / 400, 0.7)))
                    .contentShape(Rectangle())
                    .onTapGesture { onClose() }

                // 注意：不能给整块面板加 .disabled(...) 来「拖动时锁内容」——
                // SwiftUI 的 .disabled 会级联到整棵子树，连 grabber 自己已经开始的拖动手势
                // 也会被打断。内容区单独处理（见 contentInteractive），grabber 始终可交互。
                panel(bottomInset: fallbackBottom)
                    .frame(maxWidth: .infinity)
                    .frame(height: restHeight, alignment: .top)
                    .background(
                        .ultraThinMaterial,
                        in: UnevenRoundedRectangle(
                            topLeadingRadius: 34,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: 34,
                            style: .continuous
                        )
                    )
                    .clipShape(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 34,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: 34,
                            style: .continuous
                        )
                    )
                    // 拖动时整块面板跟手平移（仅 offset，不动布局）
                    .offset(y: dragTranslation)
            }
        }
        .ignoresSafeArea()
        .onDisappear {
            hideIndicatorTask?.cancel()
        }
    }

    // MARK: - 面板

    private func panel(bottomInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            grabber
            header
            // 拖动面板期间只让内容区不接收点击/滚动，避免手势竞争导致跳动
            chipScroll(bottomInset: bottomInset)
                .disabled(dragInFlight)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .clipped()
    }

    /// 面板正被拖动（几乎无位移的「点按」不算，点按由 grabber 自己处理）
    private var dragInFlight: Bool { abs(dragTranslation) > 2 }

    /// 顶部横条：整块面板**唯一**可拖动的位置。
    /// 规格对齐系统 sheet 的 grabber：36×5pt 圆角胶囊、次级标签色，触摸热区 44pt 高。
    /// 符合 HIG：可缩放面板必须提供 grabber，且点一下它在 detent 之间切换、
    /// 拖它跟手缩放，VoiceOver 也能操作。
    private var grabber: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color(.tertiaryLabel).opacity(0.55))
                .frame(width: 36, height: 5)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("调整高度")
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isExpanded ? "已展开" : "半屏")
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    dragTranslation = value.translation.height
                }
                .onEnded { value in
                    let drag = value.translation.height
                    let predicted = value.predictedEndTranslation.height
                    let animation: Animation = reduceMotion
                        ? .easeInOut(duration: 0.15)
                        : .spring(response: 0.38, dampingFraction: 0.86)

                    // 一次点按（几乎没位移）：按 HIG 在 detents 之间切换，不关闭
                    if abs(drag) < 6 && abs(predicted) < 6 {
                        withAnimation(animation) {
                            isExpanded.toggle()
                            dragTranslation = 0
                        }
                        return
                    }

                    if isExpanded {
                        if drag > 220 || predicted > 420 {
                            withAnimation(animation) {
                                dragTranslation = 0
                            }
                            onClose()
                        } else {
                            withAnimation(animation) {
                                if drag > 60 { isExpanded = false }
                                dragTranslation = 0
                            }
                        }
                    } else {
                        if drag > 140 || predicted > 300 {
                            withAnimation(animation) {
                                dragTranslation = 0
                            }
                            onClose()
                        } else {
                            withAnimation(animation) {
                                if drag < -60 || predicted < -140 { isExpanded = true }
                                dragTranslation = 0
                            }
                        }
                    }
                }
        )
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("大爆炸")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)

            Spacer()

            Button {
                onAction(.copy(selectedText))
                onClose()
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
        .padding(.top, 6)
        .padding(.bottom, 12)
    }

    private func chipScroll(bottomInset: CGFloat) -> some View {
        GeometryReader { viewport in
            ScrollView {
                FlowLayout(spacing: 6, lineSpacing: 7) {
                    ForEach(payload.chips) { chip in
                        chipView(chip)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 2)
                .padding(.bottom, bottomInset + 20)
                .background(
                    GeometryReader { content in
                        Color.clear.preference(
                            key: BigBangScrollMetricsKey.self,
                            value: BigBangScrollMetrics(
                                offset: -content.frame(in: .named("bigBangScroll")).minY,
                                contentHeight: content.size.height
                            )
                        )
                    }
                )
            }
            .coordinateSpace(name: "bigBangScroll")
            .scrollIndicators(.hidden)
            .onPreferenceChange(BigBangScrollMetricsKey.self) { metrics in
                if abs(metrics.offset - scrollOffset) > 0.5 {
                    scrollOffset = metrics.offset
                    flashIndicator()
                }
                if abs(metrics.contentHeight - contentHeight) > 0.5 {
                    contentHeight = metrics.contentHeight
                }
            }
            .overlay(alignment: .topTrailing) {
                thinScrollIndicator(viewportHeight: viewport.size.height)
            }
        }
    }

    /// 自绘细滚动条：比系统滚动条更细（3pt）、更短，滚动时才浮现，静止 0.6s 后淡出。
    @ViewBuilder
    private func thinScrollIndicator(viewportHeight: CGFloat) -> some View {
        let scrollable = contentHeight > viewportHeight + 1
        let track = max(viewportHeight - 8, 1)
        let thumbHeight = scrollable ? max(26, track * viewportHeight / max(contentHeight, 1)) : 0
        let travel = max(track - thumbHeight, 1)
        let progress = scrollable
            ? min(max(scrollOffset / max(contentHeight - viewportHeight, 1), 0), 1)
            : 0

        if scrollable {
            Capsule()
                .fill(Color(.tertiaryLabel).opacity(0.5))
                .frame(width: 3, height: thumbHeight)
                .offset(y: 4 + progress * travel)
                .padding(.trailing, 4)
                .opacity(indicatorVisible ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: indicatorVisible)
                .allowsHitTesting(false)
        }
    }

    private func flashIndicator() {
        indicatorVisible = true
        hideIndicatorTask?.cancel()
        hideIndicatorTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            indicatorVisible = false
        }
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

private struct BigBangScrollMetrics: Equatable {
    var offset: CGFloat = 0
    var contentHeight: CGFloat = 0
}

private struct BigBangScrollMetricsKey: PreferenceKey {
    static var defaultValue = BigBangScrollMetrics()
    static func reduce(value: inout BigBangScrollMetrics, nextValue: () -> BigBangScrollMetrics) {
        value = nextValue()
    }
}
