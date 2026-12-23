# 架构与自检（M0）

> 显示名 OneStep（Bundle 标识仍为 `com.phyasiko.minimaltxt`，工程名 MinimalTXT 保留以免牵动 pbxproj/工作流路径）。

## 1. 模块图

```
MinimalTXTApp
 ├─ AppDelegate ── ImportInbox ─────┐（文件 App / 分享 → URL）
 └─ RootView ───────────────────────┤
     ├─ EditorView (UIViewRepresentable)
     │    └─ Coordinator : UITextViewDelegate
     ├─ BigBangSheet ── FlowLayout / BigBang / JiebaTokenizer
     ├─ ToastView
     └─ NoteStore（@Published text / toast / scrollToken）
          ├─ clipboard.txt（Document）
          ├─ Snapshots/（20 份滚动）
          ├─ UserDefaults（lastChangeCount）
          └─ FolderSaver（bookmark）
```

单向依赖：`UI → Store → 存储`，分词器只被 BigBang 调用，不反向依赖 UI。

## 2. 三条数据入口，同一条落点

| 入口 | 触发 | 落点 |
|---|---|---|
| 剪贴板 | `scenePhase == .active` | `NoteStore.appendSection` |
| 文件打开 | `application(_:open:)` → `ImportInbox` | 同左 |
| 手写 / 粘贴 | `textViewDidChange` | `NoteStore.text` |

三条都汇到 `text` → `didSet` → `scheduleSave()`（0.4s 防抖）→ 原子写。
唯一例外是复制回剪贴板时调用 `copyToPasteboard`，会把 `lastChangeCount` 同步成
`pasteboard.changeCount`，否则自己写进剪贴板的内容会被下次进前台误收。

## 3. 落盘策略

| 时机 | 动作 |
|---|---|
| 停止输入 0.4s | `saveNow()`，`Data.write(options: .atomic)` |
| 切后台（`.background`） | `flush()`：取消防抖、立即写、镜像到已授权文件夹 |
| `.inactive` | `commitComposition()`：`resignFirstResponder()` 提交输入法组合态 |
| 冷启动 | `rotateSnapshot()` 复制一份旧文件到 `Snapshots/`，仅保留 20 份 |
| 快照写 / 删失败 | `try?` 忽略，不影响主流程 |

## 4. 文件夹授权（为什么要 bookmark）

- iOS 沙盒外目录必须由用户通过系统选择器授权一次；
- `fileImporter(.folder)` 拿到的 URL 是 security-scoped，`adopt()` 里
  `startAccessingSecurityScopedResource()` 后用 `.minimalBookmark` 存进 UserDefaults；
- 之后 `write()`：解析 bookmark → `startAccessing` → `便签.txt` 原子写 → `stopAccessing`；
- `bookmarkDataIsStale` 为真时顺带刷新；
- 解析失败或文件被删，返回 `false`，RootView 重新弹选择器。不会静默丢数据。

## 5. 分词（大爆炸）

- 词典：jieba `dict.txt` 按词频裁剪到 151,381 条（1.79MB，覆盖约 99.1% 词频质量），
  单字词全量保留；
- 算法：DAG + 最大概率路径（`log(freq) - log(total)`），未登录词按单字概率兜底；
  不引入 HMM，避免再背一份模型参数；
- 预处理：ASCII 字母数字串与 `.-_:` 作为整块（`88`、`Q4`、`18:00`），
  标点单独成块，空白跳过，emoji 原样保留；
- 线程：`prepare()` 在后台队列预热；`cut()` 走同一个串行队列 `sync`，一次只做一件事；
- 上限：`openBigBang` 截断 1500 字，避免一次炸太长导致卡顿。

## 6. 自检：容易出错的地方

| 风险点 | 处理 |
|---|---|
| 复制回剪贴板 → 又被自己收录 | `copyToPasteboard` 同步 `changeCount` |
| 来回切前后台重复插入 | `changeCount` 去重；无变化直接 return |
| 输入法组合态切后台丢字 | `.inactive` 先 `resignFirstResponder`，再在 `.background` 落盘 |
| 写一半崩溃损坏文件 | `options: .atomic` |
| 系统智能标点改坏代码 | 关掉 smart quotes / dashes / insert-delete、关闭自动更正与拼写 |
| 已选文字位置越界 | `updateUIView` 重置 text 时夹紧 selection |
| `.txt` 是 GBK 乱码 | `decodeText` 先 UTF-8 后 GB18030 |
| 词典加载阻塞主线程 | 启动预热的 background queue；cut 才 sync 等它 |
| 大爆炸返回空 | `openBigBang` 判空，不弹空 sheet |
| 首次粘贴弹窗 | iOS 16+ 系统强制，用户点一次「始终允许」后静默 |

## 7. 已知未做（M1）

- Share Extension（从微信等 App 直接分享文本，不开主 App）
- 个性化词频 / 自动新词发现
- 暗色图标的 tinted 版本
- 大爆炸词块的长按拖拽、按需二次切分
- 单元测试 target（本机无法编译，等首次 CI 构建后再补）
