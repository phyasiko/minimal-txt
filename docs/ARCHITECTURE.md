# 架构与自检（M0 · 整页替换版）

> 显示名「落纸」，版本 2.0（build 2）；Bundle 标识仍为 `com.phyasiko.minimaltxt`，工程名 MinimalTXT 保留以免牵动 pbxproj/工作流路径。

## 1. 模块图

```
MinimalTXTApp
 ├─ AppDelegate ── ImportInbox ─────┐（文件 App / 分享 → URL）
 └─ RootView ───────────────────────┤
     ├─ 当前页 EditorView (UIViewRepresentable)
     │    └─ Coordinator : UITextViewDelegate（含顶部下拉 → 历史页；菜单白名单）
     ├─ 历史页 HistoryPageView（只读，仅一条；上滑返回）
     ├─ BigBangSheet ── FlowLayout / BigBang / JiebaTokenizer
     ├─ ToastView
     └─ NoteStore（@Published text / previousText / isShowingHistory / toast / scrollTopToken / scrollBottomToken）
          ├─ clipboard.txt（当前页）
          ├─ history.txt（唯一历史页）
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

前两条走整页替换：旧 `text` 降为 `previousText`（仅此一条，不累积），新内容**原文照录**，不追加、不加时间戳。手写编辑只更新 `text`，不动历史页。
唯一例外是复制回剪贴板时调用 `copyToPasteboard`，会把 `lastChangeCount` 同步成 `pasteboard.changeCount`，否则自己写进剪贴板的内容会被下次进前台误收。

### 旧数据迁移

旧版 `clipboard.txt` 是「`M / d  HH:mm\n内容`」分段追加格式。启动时若检测到该时间戳行，取最后一段正文为当前页、倒数第二段为唯一历史，其余丢弃；写回纯原文后不再命中该格式，迁移幂等。

## 3. 落盘策略

| 时机 | 动作 |
|---|---|
| 停止输入 0.4s | `saveNow()`，当前页与历史页分别 `Data.write(options: .atomic)` |
| 切后台（`.background`） | `flush()`：取消防抖、立即写、镜像当前页到已授权文件夹 |
| `.inactive` | `commitComposition()`：`resignFirstResponder()` 提交输入法组合态 |
| 冷启动 | `rotateSnapshot()` 复制一份旧当前页到 `Snapshots/`，仅保留 20 份 |
| 快照写 / 删失败 | `try?` 忽略，不影响主流程 |

## 4. 历史页手势（阻力 + Q 弹 + 触感）

> 依据：Apple HIG《提供触感反馈》把 impact 定义为「视图卡入到位」的物理隐喻、强调按物体质量选 `.light`/`.medium` 且勿过度使用；SwiftUI 文档推荐手势收尾使用 `interactiveSpring`；`UIScrollView` 只开放 `bounces` 开关，橡皮筋阻力系数不可配置（系统按 `b = (1 - 1/(x·0.55/d + 1))·d` 压缩位移）。

- 当前页到顶后继续下拉：overscroll ≥ 45pt（约手指拉 1.3cm）给一次 `.light` 触感，形成「有阻力、再使劲一点」的临界提示；
- overscroll ≥ 90pt（约手指拉 2.9cm）松手才触发 `isShowingHistory = true`，同时给 `.medium` 触感，并以 `Animation.interactiveSpring(response: 0.32, dampingFraction: 0.72, blendDuration: 0.20)` 拉出历史页（约 3.8% 轻过冲，Q 弹但不晃）；
- `scrollViewWillBeginDragging` 预热 `.medium` 生成器，降低首次触感延迟；半程触感每次拖拽只触发一次（`didArmHistoryFeedback`），未达阈值松手即复位；
- 历史页为只读单页，只显示 `previousText`，上滑 > 50pt 伴 `.light` 触感，用同一弹簧动画返回；
- 无历史时不下拉；新内容收录时自动回到当前页并滚回顶部；
- **无障碍**：系统开启「减弱动态效果」时，转场从滑动弹簧改为 0.15s 淡入淡出（`AnyTransition.opacity` + `.easeInOut`），符合 Apple 以 dissolve 替代 slide 的准则；触感保留。

## 5. 编辑菜单（自建极简）

`editMenuForTextIn` 有意忽略 `suggestedActions`，自建 6 项菜单：基础编辑「拷贝 / 剪切 / 粘贴 / 全选」通过 `UIApplication.shared.sendAction` 派发 `UIResponderStandardEditActions` 标准选择器（`copy:` / `cut:` / `paste:` / `selectAll:`），加 App 自有的「大爆炸」「存到文件夹」。由此彻底去掉简⇄繁、自动填充、查询、翻译、搜索网页、学习、共享。「拷贝 / 剪切」执行后调用 `syncPasteboardChangeCount()`，避免下次进前台误收录。

> 不用 `UIAction.Identifier.copy` 等常量：Apple 公开的 `UIAction.Identifier` 只有 `paste*` / `newFromPasteboard` 系列，直接引用会在编译期报错。

## 6. 文件夹授权（为什么要 bookmark）

- iOS 沙盒外目录必须由用户通过系统选择器授权一次；
- `fileImporter(.folder)` 拿到的 URL 是 security-scoped，`adopt()` 里
  `startAccessingSecurityScopedResource()` 后用 `.minimalBookmark` 存进 UserDefaults；
- 之后 `write()`：解析 bookmark → `startAccessing` → `便签.txt` 原子写 → `stopAccessing`；
- `bookmarkDataIsStale` 为真时顺带刷新；
- 解析失败或文件被删，返回 `false`，RootView 重新弹选择器。不会静默丢数据。

## 7. 分词（大爆炸）

- 词典：jieba `dict.txt` 按词频裁剪到 151,381 条（1.79MB，覆盖约 99.1% 词频质量），
  单字词全量保留；
- 算法：DAG + 最大概率路径（`log(freq) - log(total)`），未登录词按单字概率兜底；
  不引入 HMM，避免再背一份模型参数；
- 预处理：ASCII 字母数字串与 `.-_:` 作为整块（`88`、`Q4`、`18:00`），
  标点单独成块，空白跳过，emoji 原样保留；
- 线程：`prepare()` 在后台队列预热；`cut()` 走同一个串行队列 `sync`，一次只做一件事；
- 上限：`openBigBang` 截断 1500 字，避免一次炸太长导致卡顿。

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

## 9. 已知未做（M1）

- Share Extension（从微信等 App 直接分享文本，不开主 App）
- 个性化词频 / 自动新词发现
- 暗色图标的 tinted 版本
- 大爆炸词块的长按拖拽、按需二次切分
- 单元测试 target（本机无法编译，等首次 CI 构建后再补）
