# 架构与自检（M0 · Apple 规范校准版 · v3.1 build 33）

> 显示名「落纸」，版本 3.1（build 33）；Bundle 标识仍为 `com.phyasiko.minimaltxt`，工程名 MinimalTXT 保留以免牵动 pbxproj/工作流路径。

## 1. 模块图

```
MinimalTXTApp
 ├─ AppDelegate ── ImportInbox ─────┐（文件 App / 分享 → URL）
 └─ RootView ───────────────────────┤
     ├─ 当前页 EditorView (UIViewRepresentable)
     │    └─ Coordinator : UITextViewDelegate（正文同步 + 键盘锁）
     ├─ BigBangSheet ── BigBang / JiebaTokenizer
     ├─ ToastView
     └─ NoteStore（@Published text / toast / scrollTopToken）
          ├─ clipboard.txt（当前页）
          ├─ 历史-YYYYMMDD-HHmmss.txt（App 文件夹里的历史 TXT，最多 10 条）
          ├─ UserDefaults（lastChangeCount）
```

单向依赖：`UI → Store → 存储`，分词器只被 BigBang 调用，不反向依赖 UI。

## 2. 三条数据入口，同一条落点

| 入口 | 触发 | 落点 |
|---|---|---|
| 剪贴板 | `scenePhase == .active` / `onAppear` | `NoteStore.replaceCurrent` |
| 文件打开 | `application(_:open:)` → `ImportInbox` | 同左 |
| 手写 / 粘贴 | `textViewDidChange` | `NoteStore.text` |

前两条走整页替换：旧 `text` 写成一个历史 TXT（`历史-YYYYMMDD-HHmmss.txt`，最多 10 条，超出删最旧），新内容**原文照录**，不追加、不加时间戳。手写编辑只更新 `text`，不碰历史文件。
唯一例外是复制回剪贴板时调用 `copyToPasteboard`，会把 `lastChangeCount` 同步成 `pasteboard.changeCount`，否则自己写进剪贴板的内容会被下次进前台误收。

### 旧数据迁移

旧版 `clipboard.txt` 是「`M / d  HH:mm\n内容`」分段追加格式。启动时若检测到该时间戳行，取最后一段正文为当前页、倒数第二段为唯一历史，其余丢弃；写回纯原文后不再命中该格式，迁移幂等。

## 3. 落盘策略

| 时机 | 动作 |
|---|---|
| 停止输入 0.4s | `saveNow()`：当前页 `Data.write(options: .atomic)` |
| 切后台（`.background`） | `flush()`：取消防抖、立即写、镜像当前页到已授权文件夹 |
| `.inactive` | `commitComposition()`：`resignFirstResponder()` 提交输入法组合态 |
| 整页替换 | 旧页写入一条历史 TXT（`writeHistoryFile`），`trimHistoryFiles` 只留最新 10 条 |
| 旧数据 | 启动迁移旧 `history.txt` 为历史 TXT 后删除；清理旧 `Snapshots/` 快照目录 |
| 历史文件写 / 删失败 | `try?` 忽略，不影响当前页主流程 |

## 4. 历史记录（不在界面里：App 文件夹里的 TXT）

> v3.1 起界面只保留首页，彻底取消历史页与「正文上方历史前缀」；历史只以 TXT 文件形式存进 App 自己的文件夹。

- 触发：`NoteStore.replaceCurrent` 整页替换时，把被替换掉的旧 `text` 写成 `Documents/历史-YYYYMMDD-HHmmss.txt`（UTF-8，原文照录，不加时间戳到正文里）；同秒重名自动加 `_1` 序号。
- 上限：`maxHistoryCount = 10`；`trimHistoryFiles` 按文件名（时间戳）排序，超出 10 条删最旧。
- 可见性：Info.plist 已开 `UIFileSharingEnabled` 与 `LSSupportsOpeningDocumentsInPlace`，用户可在「文件」App → 落纸 里看到并取用这些 TXT。
- 迁移：旧版 `history.txt`（`\u{1F}` 分隔多条）启动时分别写成历史 TXT（从旧到新给时间文件名）后删除；旧 `Snapshots/` 启动快照目录一并清理。
- 界面代码中不再存在任何 history 状态、下拉手势、颜色渐变与吸附逻辑；`EditorView` 只负责显示/编辑当前 `text`（外部整页替换时灌入并滚回顶部，自己输入时不回灌以免打断中文输入法组合态）。

## 5. 编辑菜单（任意位置长按 + 层级菜单）

- 有两套官方入口，共用 `buildMenu(selected:)`：系统原生长按走 `UITextViewDelegate.editMenuForTextIn`（保留选字与拖拽手柄），空白区域长按由 `UILongPressGestureRecognizer` 补位、`UIEditMenuInteraction.presentEditMenu(with:)` 唤出同一菜单。
- 编辑菜单保持系统默认（不再覆写 `editMenuForTextIn`，也没有「更多」分组）；原先键盘上方的三枚胶囊（复制全文 / 大爆炸 / 保存文件）已在 v3.1 build 15 移除，入口改为右下角圆形悬浮「大爆炸」按钮。
- 基础编辑通过 `UIApplication.shared.sendAction` 派发 `UIResponderStandardEditActions` 标准选择器（`copy:` / `cut:` / `paste:` / `selectAll:`）；有意忽略 `suggestedActions`，彻底去掉简⇄繁、自动填充、查询、翻译、搜索网页、学习、共享。自建 `copyToPasteboard` 写剪贴板后同步 `lastChangeCount`，避免下次进前台自收录。

> 不用 `UIAction.Identifier.copy` 等常量：Apple 公开的 `UIAction.Identifier` 只有 `paste*` / `newFromPasteboard` 系列，直接引用会在编译期报错。

## 6. 保存文件（v3.1 build 15 已移除）

- v3.1 build 15 起整套保存文件导出功能已删除：`RootView` 里的 `fileExporter` / `ExportDocument` / `fileDialogDefaultDirectory`、键盘三胶囊工具栏（`KeyboardBar.swift`）与 `FolderSaver.swift`，以及 `NoteStore.flush()` 里的 `mirrorIfPossible` 调用。
- 历史 TXT（`历史-YYYYMMDD-HHmmss.txt`）仍写入 App 自己的文件夹 Documents，用户仍可在「文件」App → 落纸 中查看，这部分不依赖 `FolderSaver`。
- 更早的 v2.2 曾用 `fileExporter` + `FileDocument` 导出 `.txt`（注意**不是** iOS 27 才有的 `WritableDocument`，部署目标 17.0 用了 Archive 必挂），现一并移除。

## 7. 分词（大爆炸）

- 词典：jieba `dict.txt` 按词频裁剪到 151,381 条（1.79MB，覆盖约 99.1% 词频质量），
  单字词全量保留；
- 算法：DAG + 最大概率路径（`log(freq) - log(total)`），未登录词按单字概率兜底；
  不引入 HMM，避免再背一份模型参数；
- 预处理：ASCII 字母数字串与 `.-_:` 作为整块（`88`、`Q4`、`18:00`），
  标点单独成块，空白跳过，emoji 原样保留；
- 线程：`prepare()` 在后台队列预热；`cut()` 走同一个串行队列 `sync`，一次只做一件事；
- 上限：`openBigBang` 截断 1500 字，避免一次炸太长导致卡顿。
- 弹窗：`BigBangSheetController`（`UIViewController`）承载 SwiftUI 内容 + `ChipBoardView`，由 `RootView` 通过 `present(controller, animated: true)` 弹出系统原生 `UISheetPresentationController`：
  - `detents = [自定义 medium(0.52), 自定义 large(maximumDetentValue)]`，默认半屏；最大档位用系统最大高度贴顶（不再手动 -44），圆角与安全区交系统；
  - `largestUndimmedDetentIdentifier = medium`：半屏不变暗、透出原文，拉大到全屏才变暗；
  - 参考系统弹窗（「文件」/ TxtEdit 截图）：顶部不显示 grabber 横条（`prefersGrabberVisible = false`，拖动/吸附仍由系统 sheet 处理）；圆角不覆写、内容不铺不透明底色（露出系统 sheet 材质），`prefersScrollingExpandsWhenScrolledToEdge = false`；
  - 词块滚动区 `ChipBoardView` 用 `CAGradientLayer` 做顶部/底部边缘柔化，且只在还有内容可滚的一侧出现（滚到顶/底或内容不足一屏自动收掉，`scrollViewDidScroll` 实时刷新）；细滚动条仍在右侧；
  - 手势分工：横向划 = 选词（自加 `UIPanGestureRecognizer`，`translation` 方向判定），纵向划 = 滚动（`UIScrollView`），滚到底后由系统 sheet 接管收缩；**划选代码（`handleSelect` / `chipID` / 手势委托 / 划选时 `isScrollEnabled = false` 冻结滚动）已固化，不要改**；
  - 复制后 `onCopyDone` 写剪贴板并 `dismiss`，`presentationControllerDidDismiss` / `onDismissed` 清理 `bangController`（delegate 在 `viewDidAppear` 挂载）。
  - v3.1 build 14：弹窗展示期间 `onKeyboardLock(true)` → `NoteStore.isKeyboardLocked` → `EditorView` 令正文 `resignFirstResponder / isEditable=false / isSelectable=false`（并拦 `textViewShouldBeginEditing` / `shouldChangeTextIn`），关闭时恢复；`presentingViewController.view` 上加透明 shield 接住面板外点击（tap 关闭弹窗、不穿透正文）；去掉外层 `UIGestureRecognizerDelegate` 遗留；
  - 仅标题栏/空白处拖动（build 14 引入，build 20/21 演进）：最初在 `presentedView` 自加 `HeaderDragFilter` 松手切档；build 20 删除该自定义 pan，标题栏起手的跟手拖拽与速度吸附全部交还系统 sheet 自带 drag pan；build 21 把 `ContentVerticalDragBlock` 收紧为「词块起手守卫」（起手命中词块才启动，不限方向），词块上任意方向滑动均进划选、空白处与标题栏仍走系统原生拖动；
  - 画选取消：`.began` 记录 `pickedBeforeDrag`（基线）；`.changed` 路径 `anchor..当前词` 与 baseline 做 XOR（`appliedRange` 去重），指尖回缩/路径变短自动撤销；位移 < 6pt 视为点按：toggle 该词。
  - v3.1 build 15：删除键盘上方三胶囊工具栏（`KeyboardBar.swift`）、`FolderSaver.swift`、`fileExporter` / `ExportDocument` 整套保存文件导出功能；首页改为右下角圆形悬浮「大爆炸」按钮（`glassEffect(.regular.interactive(), in: .circle)`，iOS 26 以下用 `ultraThinMaterial` 圆底 + 细描边），用 `KeyboardInsetObserver` 监听 `keyboardWillChangeFrame` 计算「键盘插入高度 − 底部安全区」并随键盘上移/收起回位；`BigBangSheetController` 设 `isModalInPresentation = true` 禁止下滑关闭，`presentationControllerDidAttemptToDismiss` 里把档位复位；`ChipBoardView.scrollView.alwaysBounceVertical = true` 让滚到顶的下拉由滚动视图自己回弹；点按用独立 `UITapGestureRecognizer`（`scrollView` 上）按 `chipID(at:)` 命中后 toggle `picked` 并 `onSetPicked`；`handleSelect` 的 `.changed` 先本地写 `picked = target` 再回调，`.ended` 只收尾不 toggle。

  - v3.1 build 16：`BigBangSheetController` 在 `viewDidAppear` / `viewDidLayoutSubviews` 幂等挂 `ContentVerticalDragBlock`（挂在 `ChipBoardView` 上，即词块滚动视图所在视图）：一个只做手势仲裁、不做位移的 `UIPanGestureRecognizer`，`gestureRecognizerShouldBegin` 只在纵向为主时启动，`shouldRecognizeSimultaneouslyWith` 只放行词块自己的滚动 pan、横向划选 pan、点按 tap，`shouldBeRequiredToFailBy` 让非同视图的其它 pan（系统 sheet 拖动 pan）等它失败才启动 → 内容区下拉只滚词块/到顶回弹，面板不再被拖着上下滑。`RootView` 新增 `@State keyboardVisible`（由 `KeyboardInsetObserver` 的 `visible` 绑定驱动：`inset > 1` 即可见），右下角按钮在 `sparkles`（点开大爆炸）与 `keyboard.chevron.compact.down`（点收起键盘 `resignFirstResponder()`）之间交叉淡入缩放切换（0.22s，减弱动态 0.15s），`accessibilityLabel` 随态切换。

  - v3.1 build 17：`RootView` 删掉手算的 `keyboardInset`，底部 overlay 只留 `.padding(.bottom, bangButtonMargin)`，按钮上移完全交给 SwiftUI 键盘安全区避让（修复 build 15/16 因「SwiftUI 避让 + 手算 inset」双重上移，导致键盘升起后按钮飞到屏幕上部的问题）；键盘观察器简化为 `KeyboardVisibilityObserver`（只维护 `visible` 布尔，`window.convert(frame, from: nil)` 算遮挡高度，驱动按钮双态图标）；词块改窄扁：`chipMinHeight 44→30`、左右 padding `10/5→7/5`、`spacing 6→5`、`lineSpacing 7→5`、`cornerRadius 9→7`（15pt 字下单字约 29×30pt 近窄正方形）；`ChipBoardView.handleSelect` 由「与基线 XOR 翻转」改为按起手词状态分模式：`.began` 记 `dragRemoving = picked.contains(anchorID)`，`.changed` 添加模式 `formUnion(path)`、取消模式 `subtract(path)`，与已选重合不再被取消。
  - 注：v3.1 build 15 的 `KeyboardInsetObserver` 描述已被 build 17 取代（见上一条），历史记录保留。

  - v3.1 build 18：`ChipBoardView.updateEdgeFade()` 改为固定柔和渐隐（`CAGradientLayer` mask，`topStop = 14/height`、`bottomStop = 1 - 22/height`），不再按 `contentSize`/`contentOffset` 判断「是否可滚」来收起（修复内容不足一屏时上滑失去边缘模糊过渡的问题）。
  - v3.1 build 19：①「大爆炸 / 复制」标题栏作为固定导航栏独立在 `ChipBoardView` 之外（渐隐 mask 只挂在 `ChipBoardView.layer`，标题栏永不参与渐隐）；词块滚动区加固定过渡留白 `contentInset.top = 16` / `bottom = 22`（`topFadeHeight`/`bottomFadeHeight` 同时作为渐隐带高度），`pendingTopSnap` 在首次布局/重建词块时把 `contentOffset.y` 对齐到 `-contentInset.top`，首行默认排在渐隐带下方，上滑进入渐隐带才淡出；细滚动条回调把 `contentOffset` 折算掉顶部留白、总高含上下 contentInset。②最大档位 `large` 由 custom `maximumDetentValue` 改为系统内置 `UISheetPresentationController.Detent.large()`，让系统对高度、两侧宽度边距（拉大时两侧空隙收拢）和圆角做同一套连续插值；`applyHeaderDrag` 在 `sheet.animateChanges` 内同时 `self.view.layoutIfNeeded()`，内容与外框同事务过渡。
  - v3.1 build 20（HIG Sheets/Detents 原生化）：删除 `HeaderDragFilter` 与其 `animateChanges` 松手硬切，标题栏切档直接使用系统 sheet 自带 drag pan（跟手、速度吸附、原生 spring，不手写动画/不覆写系统 spring）；保留 `ContentVerticalDragBlock` 拦截词块区起手拖动、`isModalInPresentation = true` 禁止下滑关闭、`prefersGrabberVisible = false` 无横条、`largestUndimmedDetentIdentifier = medium` 半屏不变暗全屏变暗；`ChipBoardView.layoutSubviews` 加宽度/底部留白守卫（`layoutChips` 拆分），避免跟手拖拽期间高频布局重排所有词块掉帧。
  - v3.1 build 21：`ChipBoardView.isOnChip(at:)`（还原起手点 + 2pt 容差）成为手势分工唯一判据；`select` pan 不限横向、词块起手任意方向都进划选并冻结 `scrollView.isScrollEnabled`；`ContentVerticalDragBlock` 仅在起手命中词块时启用（不限方向）以压住系统 sheet pan，起手在空白处/标题栏时不启用、系统原生跟手与弹簧完全保留；不覆盖 `scrollView.panGestureRecognizer.delegate`；未选中词块背景从动态 `secondarySystemFill` 改为按 `userInterfaceStyle` 的固定不透明 RGB，选中态用 `UIColor.tintColor.resolvedColor(with:)` 预解析（**已被 build 23 取代**，固定 RGB 在深色外观下误显白底）；`hosting/view/contentView` 全部显式 `.clear`。
  - v3.1 build 22：`RootView.onChange(of: scenePhase)` 在 `.background` 时置空 `bangController` 并调用 `BigBangSheetController.dismissForAppBackground()`（`dismiss(animated: false)`，`guard presentingViewController != nil && !isBeingDismissed`）；进后台含随后被系统关闭/杀进程，`viewWillDisappear` 同步清 shield 与键盘锁，回前台弹窗不残留。
  - v3.1 build 23：恢复 `applyStyle` 原文字与选中态动态语义色（`.white`/`.secondaryLabel`/`.label` + `UIColor.tintColor`），删掉 `traitCollectionDidChange` 与预解析；未选中背景改用 `UIColor { traits in ... }` 动态 provider（**已被 build 24 取代**：iOS 26 medium 档仍会把 `UILabel.backgroundColor` 动态色重解析成当前 `.label`，出现黑底黑字/白底白字）。
  - v3.1 build 24：尝试把固定不透明 CGColor 直接写入 `label.layer.backgroundColor` 绕开动态色解析（真机 medium 档仍被系统覆盖成 `.label`，证明该路不通）。
  - v3.1 build 31：`RootView` 空态移除最后一行文字 `Text("直接开始写")`，改由 `PenTouchPaperMark`（纯 SwiftUI `Path` 矢量：钢笔笔尖轮廓 + 中缝 + 纸面基线 + 落笔点，系统语义色 `.tertiaryLabel`，44×44，位置与正文首行齐平）承托；`if store.text.isEmpty` 条件渲染，一旦有文字立即消失，不叠加残影。右下角悬浮按钮与 Toast 交互不变。
  - v3.1 build 30：按用户指示精简弹窗视觉：① 撤掉 `ChipBoardView` 底部渐隐遮罩与 `bottomFadeHeight`，`edgeFadeLayer` 改为两段 `[clear, black]` 只做顶部 `topFadeHeight=16` 柔化，`scrollView.contentInset.bottom` 归零，词块自然显示到弹窗底部；② 头部「复制」按钮改 `Button("复制").buttonStyle(.glass)`（iOS 26 Liquid Glass 胶囊，纯两字、无图标/自定底色，`#available(iOS 26.0, *)` 兼容 iOS 17 部署目标）；过渡期不透明背衬与静止态系统语义色保持不变。
  - v3.1 build 29：真机 103 帧录屏逐帧采样证实方案 A 不足（词块半屏 `(54,54,54)` → 过渡亮到 `(88~92)`、峰值 `(116,116,116)` → 全屏 `(49,48,50)`，sheet 背景仅 `(28,28,28)`→`(26,25,27)`）。在方案 A 基础上叠加方案 B：`ChipBoardView` 新增 `chipBackdrops`（每个词块一个独立 `UIView`，静止态隐藏），`opaqueChipFill(for:)` 用当前 trait 实时把系统语义色 `secondarySystemFill` 合成到不透明的 `tertiarySystemBackground` 上得到等效不透明 CGColor（不写死全局 RGB）；切档高度插值期间启用背衬并把 `label.backgroundColor` 置 clear，停稳 0.18s 后一并恢复背衬隐藏、系统语义色与 `edgeFadeLayer`。独立 `UIView` 避开 build 24 中 `UILabel` 背景被系统覆盖的坑。
  - v3.1 build 28：`RootView` 空态占位文案由「粘贴进来，或者直接开始写」精简为「直接开始写」，去掉粘贴引导；注释同步，正文入口与剪贴板收录逻辑未动。
  - v3.1 build 27：针对 medium ↔ large 过渡瞬闪做最小隔离，不动静止态语义色与系统原生切档：`ChipBoardView` 新增 `updateDetentMaskFreeze()`，`layoutSubviews` 检测到 `bounds.height` 变化时临时 `layer.mask = nil`（避开 `edgeFadeLayer` 强制离屏合成导致半透明 `secondarySystemFill` 瞬亮），每次高度变化重置 0.18s 恢复任务，高度稳定后包 `CATransaction.setDisableActions(true)` 调 `updateEdgeFade()` 并恢复 `layer.mask = edgeFadeLayer`；首次布局记基线不触发，滚动词块高度不变不触发。
  - v3.1 build 26：后台关弹窗时机从 SwiftUI `scenePhase == .background` 移到 `AppDelegate.applicationDidEnterBackground(_:)`（Apple 官方在返回后才拍切换器快照；SwiftUI scenePhase 通知更晚，dismiss 被拖到回前台才生效、重开时闪现）；新增 `BigBangSheetController.dismissActiveForBackground()` 沿呈现链查找并同步 dismiss，`dismissForAppBackground()` 改为先同步触发 `onDismissed` 清 `@State` 再无动画 dismiss。
  - v3.1 build 33：`BigBangSheetContent.chipBoard` 加 `.frame(maxHeight: .infinity)` 铺满 sheet，解决 `ChipBoardView.bounds.height` 不随切档变化导致 build 27/29/32 过渡期冻结与背衬从未触发的根因，恢复延时 0.18s→0.35s；底部零遮罩。`RootView` 空态 `PenTouchPaperMark` 居中放大到 96×96 并水平镜像（笔杆在右、笔尖朝左下落笔点）。
  - v3.1 build 32：pstack 审视后全量优化——后台 `store.flush()` 并入 `AppDelegate.applicationDidEnterBackground(_:)`（由 `RootView.onAppear` 注册 `AppDelegate.activeStore`，`scenePhase` 去掉 `.background` 分支）；过渡期背衬加固：`clearChipLabelBackgrounds()` 同时清空 `UILabel.backgroundColor` 与 `layer.backgroundColor`，切档每帧复写，保证背衬不被系统反盖；删七处死代码（`BangAction`、`FlowLayout.swift`、`EditorView.onBigBang`、`NoteStore.insertInline` / `syncPasteboardChangeCount` / `scrollBottomToken`、`ChipBoardView.bottomInset`）；`ToastView` 圆点由写死 `Color.green` 改系统语义色 `Color(.systemGreen)`；手势仲裁、静止态语义色与原生 sheet 未动。
  - v3.1 build 25：用户明确「都用系统自带的，就当作是一个系统的弹窗」。撤销 build 21～24 的全部自定义颜色与自绘方案，恢复 build 19 的 `UILabel` + 纯系统语义色（未选中 `secondarySystemFill`、文字 `.label` / `.secondaryLabel`、选中 `UIColor.tintColor` + `.white`），深浅外观/材质/切档插值全部由系统管理；手势仲裁（build 21）、原生 sheet 切档（build 20）、后台关弹窗（build 22）保持不变。
## 8. 自检：容易出错的地方

| 风险点 | 处理 |
|---|---|
| 复制回剪贴板 → 又被自己收录 | `copyToPasteboard` 与菜单「拷贝 / 剪切」后均同步 `changeCount` |
| 来回切前后台重复替换 | `changeCount` 去重 + `raw == text` 判等 |
| 输入法组合态切后台丢字 | `.inactive` 先 `resignFirstResponder`；`AppDelegate.applicationDidEnterBackground(_:)` 同步 `store.flush()`，早于系统拍切换器快照 |
| 写一半崩溃损坏文件 | `options: .atomic` |
| 系统智能标点改坏代码 | 关掉 smart quotes / dashes / insert-delete、关闭自动更正与拼写 |
| 已选文字位置越界 | `updateUIView` 重置 text 时夹紧 selection |
| `.txt` 是 GBK 乱码 | `decodeText` 先 UTF-8 后 GB18030 |
| 词典加载阻塞主线程 | 启动预热的 background queue；cut 才 sync 等它 |
| 大爆炸返回空 | `openBigBang` 判空，不弹空 sheet |
| 首次粘贴弹窗 | iOS 16+ 系统强制，用户点一次「始终允许」后静默 |

## 9. Apple 官方设计规范对照

| 触点 | 官方依据 | 本 App 处理 | 状态 |
|---|---|---|---|
| 状态栏/底部边缘 | HIG《状态栏》：滚动内容不能与系统区域硬撞 | iOS 26 `UIScrollEdgeEffect` 只对有固定栏的页面生效；改为正文铺满整屏 + `CAGradientLayer` 上下渐隐蒙版（`SoftEdgeTextView`），`contentInset` 手动按窗口安全区设置 | 已修（v2.3） |
| 编辑菜单层级 | `UITextInput.editMenu` / `UIEditMenuInteractionDelegate` 嵌套子菜单 | 一级四项基础编辑（拷贝 / 剪切 / 粘贴 / 全选），保持系统默认菜单，不加「更多」分组；大爆炸改由右下角圆形悬浮按钮打开 | 合格（v3.1 build 15 简化） |
| 任意位置长按 | `UIEditMenuInteraction.presentEditMenu(with:)` | 长按即选中落点下的词并弹菜单；按住继续滑动按原生手感扩选文字；不要求先选字 | 已修（v2.3） |
| 标准编辑动作 | `UIResponderStandardEditActions` | `sendAction` 派发 `copy:` / `cut:` / `paste:` / `selectAll:` | 合格 |
| 触感反馈 | HIG《提供触感反馈》：impact 对应「卡入到位」，按质量选样式 | 半程 `.light`，拉出/返回 `.rigid`（刚性干脆、不过重），复用实例并 `prepare()` | 已修（v2.1） |
| 交互手势收尾 | SwiftUI `Animation.interactiveSpring` | `response 0.32 / dampingFraction 0.72 / blendDuration 0.20` | 合格 |
| 转场方向 | HIG Motion：转场应与手势方向一致 | 历史页 `.move(edge: .bottom)` 从下方顶入、首页 `.move(edge: .top)` 向上让位；动画绑在 `Group` 容器 `.animation(_, value:)` 上，否则看不见 | 已修（v2.2） |
| 减弱动态效果 | Apple Reduce Motion：以 dissolve 替代 slide/zoom | 页面转场、Toast、BigBang 按钮统一走 opacity / nil；触感保留 | 已补齐（v2.1） |
| 触控目标 | HIG：可点区域不小于 44×44pt | 大爆炸词块 `.frame(minHeight: 44)` | 已修（v2.1） |
| VoiceOver | HIG 无障碍标签与特征 | 词块加 `.accessibilityElement/AddTraits(.isButton)/Label/Value` | 已补（v2.1） |
| 文本输入 | HIG 文本输入、不擅自改写用户输入 | 关闭 smart quotes/dashes/insert-delete、自动更正、拼写与自动大写 | 合格 |
| 深色模式与材质 | HIG Color / Materials | 语义色 `.label` / `.systemBackground` / `.secondarySystemFill`、`.ultraThinMaterial`，明暗两套图标 | 合格 |
| 启动画面 | HIG Launch Screen | `UILaunchScreen` + `LaunchPaper` 颜色 | 合格 |
| 模态呈现 | HIG Sheets | `.presentationDetents([.medium, .large])`、拖拽指示、材质背景 | 合格 |
| 保存文件 | SwiftUI `fileExporter` + `FileDocument`（iOS 14+） | v3.1 build 15 已移除保存文件导出功能、`ExportDocument`、`FolderSaver` 与键盘三胶囊；历史 TXT 仍写 Documents，文件 App 可见 | 已移除（v3.1 build 15） |
| 编辑菜单可用性 | 原生编辑器（备忘录/信息）行为：动作按状态灰掉 | 无选区时「拷贝/剪切」禁用、剪贴板无文本时「粘贴」禁用、空文档时「全选」禁用（`UIAction.attributes: .disabled`） | 已补（v2.2） |
| 隐私与剪贴板 | iOS 16+ 粘贴权限、最小必要读取 | 仅 `.active` / `onAppear` 读 `UIPasteboard.general`，同步 `changeCount` 防自收 | 合格 |
| 后台生命周期 | App Lifecycle | `.inactive` 提交输入法组合态，`.background` 立即原子写（不再做文件夹镜像） | 合格 |
| 动态类型 Dynamic Type | HIG Typography | 正文固定 17pt，属产品有意取舍：保持原文排版一致、代码不因字号变化折行失控；辅助文案同样固定字号 | 已知取舍 |

## 10. 已知未做（M1）

- Share Extension（从微信等 App 直接分享文本，不开主 App）
- 个性化词频 / 自动新词发现
- 暗色图标的 tinted 版本
- 大爆炸词块的长按拖拽、按需二次切分
- 单元测试 target（本机无法编译，等首次 CI 构建后再补）
