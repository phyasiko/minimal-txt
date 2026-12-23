# 架构与自检（M0 · Apple 规范校准版 · v2.2）

> 显示名「落纸」，版本 3.0（build 12）；Bundle 标识仍为 `com.phyasiko.minimaltxt`，工程名 MinimalTXT 保留以免牵动 pbxproj/工作流路径。

## 1. 模块图

```
MinimalTXTApp
 ├─ AppDelegate ── ImportInbox ─────┐（文件 App / 分享 → URL）
 └─ RootView ───────────────────────┤
     ├─（无自建遮罩）状态栏边缘走系统 UIScrollEdgeEffect(.soft)
     ├─ 当前页 EditorView (UIViewRepresentable)
     │    └─ Coordinator : UITextViewDelegate / UIGestureRecognizerDelegate /
     │       UITextViewDelegate（历史块 + 正文同一文本视图；下拉露历史；二级菜单）
     ├─ BigBangSheet ── FlowLayout / BigBang / JiebaTokenizer
     ├─ ToastView
     └─ NoteStore（@Published text / history[最多3] / toast / scrollTopToken / scrollBottomToken）
          ├─ clipboard.txt（当前页）
          ├─ history.txt（最多 3 条历史，\u{1F} 分隔）
          ├─ Snapshots/（20 份滚动）
          ├─ UserDefaults（lastChangeCount）
          └─ FolderSaver（bookmark）
```

单向依赖：`UI → Store → 存储`，分词器只被 BigBang 调用，不反向依赖 UI。

## 2. 三条数据入口，同一条落点

| 入口 | 触发 | 落点 |
|---|---|---|
| 剪贴板 | `scenePhase == .active` / `onAppear` | `NoteStore.replaceCurrent` |
| 文件打开 | `application(_:open:)` → `ImportInbox` | 同左 |
| 手写 / 粘贴 | `textViewDidChange` | `NoteStore.text` |

前两条走整页替换：旧 `text` 压入 `history`（最多 3 条，新的在前），新内容**原文照录**，不追加、不加时间戳。手写编辑只更新 `text`，不动历史。
唯一例外是复制回剪贴板时调用 `copyToPasteboard`，会把 `lastChangeCount` 同步成 `pasteboard.changeCount`，否则自己写进剪贴板的内容会被下次进前台误收。

### 旧数据迁移

旧版 `clipboard.txt` 是「`M / d  HH:mm\n内容`」分段追加格式。启动时若检测到该时间戳行，取最后一段正文为当前页、倒数第二段为唯一历史，其余丢弃；写回纯原文后不再命中该格式，迁移幂等。

## 3. 落盘策略

| 时机 | 动作 |
|---|---|
| 停止输入 0.4s | `saveNow()`，当前页与历史分别 `Data.write(options: .atomic)` |
| 切后台（`.background`） | `flush()`：取消防抖、立即写、镜像当前页到已授权文件夹 |
| `.inactive` | `commitComposition()`：`resignFirstResponder()` 提交输入法组合态 |
| 冷启动 | `rotateSnapshot()` 复制一份旧当前页到 `Snapshots/`，仅保留 20 份 |
| 快照写 / 删失败 | `try?` 忽略，不影响主流程 |

## 4. 历史记录（不是独立页面：正文上方的只读前缀）

> v2.8 起取消独立历史页。历史最多 3 条，直接排在同一个 `UITextView` 的正文上方，
> 像一份很长的文档把上一段藏在首页上方：初始停在「正文顶部」，往下拉就把历史顶出来。

- 结构：`textView.text = String(repeating: "\n", count: 12) + history.reversed().map { $0 + "\n\n" }.joined() + text`（开头 12 行空行是「虚空」留白，历史完全拉出后继续下拉才露出）；前缀（历史块）只读（`shouldChangeTextIn` 拒绝其范围编辑），颜色按露出比例渐变（`EditorStyle.historyColor(fade:)`，0 = 完全不可见、1 = 淡色），正文用默认色；`sync` 重新灌入文本前记录是否停在正文顶部，灌完恢复 `restAtBodyTop`，避免 `textView.text =` 重置 offset 露出历史；
- 初始位置：`bodyTopOffset` = 前缀排版高度 − `adjustedContentInset.top`（前缀高度用 `NSLayoutManager.lineFragmentRect` 的行片段坐标算，不含 `textContainerInset.top`；这样正文/历史首行与无历史时一样落在安全区 + 14pt）；`restAtBodyTop` 把 `contentOffset.y` 设为它 → 正文满屏、历史藏在上面；
- 短文本也要能藏：`updateHistoryBottomInset` 在 `SoftEdgeTextView.extraBottomInset` 上补底部滚动余量，使 `bodyTopOffset` 一定可达（否则 UIScrollView 会把 offset 夹回内容顶部，历史就露在首页了）；正文底部回弹交还 UIScrollView，不再自己 clamp；
- 下拉露历史：`scrollViewDidScroll` 里同步 `updateHistoryFade`（`shown = max(0, bodyTopOffset - contentOffset.y)`，按历史块总高归一化后 smoothstep、量化到 0.02 只改前缀颜色）；`revealedHistory = max(0, bodyTopOffset - contentOffset.y)`，从正文顶部起手拖拽、露出过 60pt 给一次 `.light`；松手 `scrollViewWillEndDragging` 设置 `targetContentOffset`：露出 ≥ `min(历史块高度 45%, 200pt)` → 落在历史顶部（`historyTopOffset` = 留白高度 − adjustedTop）+ `.rigid`，否则弹回正文顶部；由 UIScrollView 自己减速到目标，无惯性时用 `UIView.animate` 弹簧收尾（减弱动态效果时改 0.18s 淡动）；
- 仅在「拖拽起手点在正文顶部 4pt 内」才判定为主动下拉（轻震/rigid）；展开后历史区作为长文档可自由停留阅读；正文区惯性落点若会滑进历史区则收在正文顶部（历史只能靠主动下拉出现）；
- 历史顶部上方的 12 行留白不允许停住：`clampScrollToReadingRange` 只负责把落在留白区的 offset 收回历史顶部；
- 无历史时不下拉；新内容收录（`scrollTopToken`）回到正文顶部；
- 写回：`textViewDidChange` 只取 `prefixLength` 之后的正文写回 `store.text`，不在输入中重套属性（避免打断中文输入法组合态）。

## 5. 编辑菜单（任意位置长按 + 层级菜单）

- 有两套官方入口，共用 `buildMenu(selected:)`：系统原生长按走 `UITextViewDelegate.editMenuForTextIn`（保留选字与拖拽手柄），空白区域长按由 `UILongPressGestureRecognizer` 补位、`UIEditMenuInteraction.presentEditMenu(with:)` 唤出同一菜单。
- 编辑菜单保持系统默认（不再覆写 `editMenuForTextIn`，也没有「更多」分组）；大爆炸与保存文件由键盘上方三枚胶囊提供（v2.9 起）。
- 基础编辑通过 `UIApplication.shared.sendAction` 派发 `UIResponderStandardEditActions` 标准选择器（`copy:` / `cut:` / `paste:` / `selectAll:`）；有意忽略 `suggestedActions`，彻底去掉简⇄繁、自动填充、查询、翻译、搜索网页、学习、共享。「拷贝 / 剪切」执行后调用 `syncPasteboardChangeCount()`，避免下次进前台误收录。

> 不用 `UIAction.Identifier.copy` 等常量：Apple 公开的 `UIAction.Identifier` 只有 `paste*` / `newFromPasteboard` 系列，直接引用会在编译期报错。

## 6. 保存文件（系统 `fileExporter`，不是文件夹书签）

> v2.2 起废弃「选一次目录、之后静默写入」的 `FolderSaver` 模式：真机上点「存入文件夹」直接闪退。

- 菜单项改调 SwiftUI 原生 `fileExporter(isPresented:document:contentTypes:defaultFilename:onCompletion:onCancellation:)`；
- 文稿类型 `ExportDocument: FileDocument`（**不是** `WritableDocument`——那是 iOS 27 才有的协议，本工程部署目标 17.0，用了 Archive 必挂）；
- `contentTypes: [.utf8PlainText]`，默认文件名 `落纸.txt`，用户可选任意位置（含「我的 iPhone」与 iCloud 云盘）；
- 成功 toast「已保存到『文件名』」，失败 toast「保存失败」，取消走 `onCancellation` 静默（HIG：取消不是错误）；
- `FolderSaver.swift` 仍留在工程里但已无 UI 调用（`NoteStore.flush()` 里那行 `mirrorIfPossible` 是 no-op，`hasFolder` 永远 false），属无害遗留，后续可删。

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
  - `detents = [自定义 medium(0.52), 自定义 large(maximumDetentValue - 44)]`，默认半屏；
  - `largestUndimmedDetentIdentifier = medium`：半屏不变暗、透出原文，拉大到全屏才变暗；
  - `prefersGrabberVisible = true`（系统横条，点按切档位、拖动跟手）、`preferredCornerRadius = 34`、`prefersScrollingExpandsWhenScrolledToEdge = false`；
  - 手势分工：横向划 = 选词（自加 `UIPanGestureRecognizer`，`translation` 方向判定），纵向划 = 滚动（`UIScrollView`），滚到底后由系统 sheet 接管收缩。
  - 复制后 `onCopyDone` 写剪贴板并 `dismiss`，`presentationControllerDidDismiss` / `onDismissed` 清理 `bangController`。

## 8. 自检：容易出错的地方

| 风险点 | 处理 |
|---|---|
| 复制回剪贴板 → 又被自己收录 | `copyToPasteboard` 与菜单「拷贝 / 剪切」后均同步 `changeCount` |
| 来回切前后台重复替换 | `changeCount` 去重 + `raw == text` 判等 |
| 输入法组合态切后台丢字 | `.inactive` 先 `resignFirstResponder`，再在 `.background` 落盘 |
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
| 编辑菜单层级 | `UITextInput.editMenu` / `UIEditMenuInteractionDelegate` 嵌套子菜单 | 一级四项基础编辑 + 「更多」（**带标题**才渲染出 › 箭头，空标题会变成空项）；二级仅大爆炸与存到文件夹 | 已修（v2.2） |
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
| 保存文件 | SwiftUI `fileExporter` + `FileDocument`（iOS 14+） | 菜单「存到文件夹」改为系统文件选择器，`contentTypes: [.utf8PlainText]`、默认名 `落纸.txt`、默认目录 Documents（`fileDialogDefaultDirectory`，iOS 17+）；`onCancellation` 静默（取消不当错误）；`UIFileSharingEnabled` 打开，文件 App 可看到 Documents | 已修（v2.2，修复闪退） |
| 编辑菜单可用性 | 原生编辑器（备忘录/信息）行为：动作按状态灰掉 | 无选区时「拷贝/剪切」禁用、剪贴板无文本时「粘贴」禁用、空文档时「全选」禁用（`UIAction.attributes: .disabled`） | 已补（v2.2） |
| 隐私与剪贴板 | iOS 16+ 粘贴权限、最小必要读取 | 仅 `.active` / `onAppear` 读 `UIPasteboard.general`，同步 `changeCount` 防自收 | 合格 |
| 后台生命周期 | App Lifecycle | `.inactive` 提交输入法组合态，`.background` 立即原子写 + 文件夹镜像 | 合格 |
| 动态类型 Dynamic Type | HIG Typography | 正文固定 17pt，属产品有意取舍：保持原文排版一致、代码不因字号变化折行失控；辅助文案同样固定字号 | 已知取舍 |

## 10. 已知未做（M1）

- Share Extension（从微信等 App 直接分享文本，不开主 App）
- 个性化词频 / 自动新词发现
- 暗色图标的 tinted 版本
- 大爆炸词块的长按拖拽、按需二次切分
- 单元测试 target（本机无法编译，等首次 CI 构建后再补）
