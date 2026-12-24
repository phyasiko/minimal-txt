# 落纸（极简 TXT）

打开就是一张纸。没有按钮，没有导航栏，没有设置，没有版本号。

- 进入前台自动收录剪贴板：**整页替换**为剪贴板原文，不追加、不加时间戳、不加任何装饰
- 界面只保留首页，没有历史页、也没有历史前缀：每次整页替换时，被替换掉的旧页面自动写成 App 文件夹（「文件」App → 落纸）里的 TXT（`历史-时间戳.txt`），最多保留 10 条，超出自动删最旧的
- 正文铺满整屏（含状态栏与底部横条区域），以渐隐蒙版让文字在上下边缘柔和淡出，不被安全区硬切半行
- 停止输入 0.4s 自动保存，切后台立即落盘，原子写
- 选字走系统原生（长按选字、拖动扩选）；编辑菜单保持系统默认，不加额外分组
- 右下角一枚圆形悬浮按钮：键盘收起时是「大爆炸」，键盘弹出时随键盘上移并逐渐变成「收起键盘」；已去掉「复制 / 保存文件」两个旧胶囊（以及保存文件的整套导出功能）
- 深色模式跟随系统；App 图标有明暗两套
- 支持「打开方式 / 文件 App」直接打开 `.txt`（`LSHandlerRank = Owner`）

## 状态

v3.1（build 33）：① 首页空态矢量放大至 96×96 并居中，路径水平镜像为笔杆在右、笔尖朝左下落笔点（「手往右、指往左」）；② 修正切档闪烁长期无效的根因——`BigBangSheetContent.chipBoard` 加 `.frame(maxHeight: .infinity)` 铺满标题栏以下的整个 sheet，使 `ChipBoardView.bounds.height` 随切档连续变化、过渡期摘 mask 与不透明背衬终于真正触发，同时弹窗底部零遮罩；冻结恢复延时延至 0.35s 覆盖系统弹簧余振。v3.1（build 32）：按 pstack 只读审视做全量清理——① 后台落盘与弹窗关闭统一收进 `AppDelegate.applicationDidEnterBackground(_:)`，赶在系统拍切换器快照前同步 `flush()`，消除防抖 0.4s 窗口内最后输入丢失风险；② 加固切档过渡期背衬前提，彻底清空 `UILabel` 自身背景（含 `layer.backgroundColor`）并在切档每帧复写，避免被系统材质插值反盖；③ 删除七处死代码（`BangAction`、`FlowLayout.swift`、`EditorView.onBigBang`、`NoteStore.insertInline` / `syncPasteboardChangeCount` / `scrollBottomToken`、`ChipBoardView.bottomInset`）；④ `ToastView` 圆点改用系统语义色 `Color(.systemGreen)`；手势仲裁与静止态系统语义色不动。v3.1（build 31）：首页所有文字清空，空态改为纯 SwiftUI `Path` 矢量图形「钢笔笔尖悬在纸面基线上方、正对落笔点」（系统语义色 `.tertiaryLabel`），有文字即消失。v3.1（build 30）：大爆炸弹窗只保留顶部渐隐（词块滚入导航栏时淡出），撤掉底部遮罩与底部过渡留白；「复制」改为 iOS 26 Liquid Glass 胶囊按钮（`.buttonStyle(.glass)`，纯两个字，无图标与自定义底色，iOS 17 部署目标下用 `#available` 保护）。v3.1（build 29）：按真机录屏逐帧色值定位到切档瞬闪根因——半屏静止词块 `(54,54,54)` → 上拉过渡亮到 `(88~92)` 峰值 `(116,116,116)` → 全屏静止 `(49,48,50)`，而 sheet 背景稳定在 `(28→26)`；方案 A（摘 `layer.mask`）未消除。改为过渡期临时启用由系统语义色实时合成的不透明词块背衬（静止态隐藏、仍为 `secondarySystemFill` / `.label` / `tintColor`），停稳 0.18s 后恢复。v3.1（build 28）：首页空态占位文案由「粘贴进来，或者直接开始写」改为「直接开始写」，去掉粘贴引导；其余同 build 27（切档过渡期临时摘 `layer.mask` 治瞬闪，静止态系统语义色不变）。v3.1（build 27）：静止态仍为系统语义色（`secondarySystemFill` / `.label` / `tintColor`），只单独处理 medium ↔ large 过渡瞬闪：切档高度插值期间临时摘掉 `ChipBoardView.layer.mask`（`edgeFadeLayer` 离屏合成会让半透明填充瞬亮），高度稳定约 0.18s 后无动画恢复，静止态边缘渐隐与系统原生切档手势不变。v3.1（build 26）：修正大爆炸弹窗后台关闭时机——改在 `AppDelegate.applicationDidEnterBackground(_:)` 返回前同步收起（早于系统拍 App 切换器快照），`onDismissed` 同步清空外层引用，消除重开 App 瞬间弹窗闪一下的问题（词块仍为系统语义色，同 build 25）。v3.1（build 25）：按「都用系统自带的，当作一个系统的弹窗」的指示，大爆炸词块恢复到 build 19 的纯系统语义色（`UILabel` + `secondarySystemFill` / `.label` / `tintColor`），撤销 build 21～24 的固定 RGB、动态 provider、固定 CGColor 与自绘词块，深浅外观、材质与切档全部交系统处理；手势仲裁、系统原生切档与后台关弹窗保留。v3.1（build 24）：大爆炸词块背景改写入 `layer.backgroundColor` 固定不透明 CGColor（浅 `#E9E9EB` / 深 `#38383C`，选中为系统蓝），文字保持原系统动态语义色；修复 iOS 26 sheet 半屏档把 `UILabel.backgroundColor` 动态色重解析成 `.label` 导致黑底黑字/白底白字的问题，拉动窗口全过程词块背景恒定。v3.1（build 23）：恢复大爆炸词块文字与选中态的系统动态语义色，未选中背景改为只按深浅外观解析的不透明动态色，兼顾深色模式可读性与半屏/全屏切档不闪烁。v3.1（build 22）：App 进入后台或被关闭时大爆炸弹窗自动无动画关闭（回前台不再残留、键盘锁与透明遮罩同步清理）。v3.1（build 21）：大爆炸词块区起手后横/纵/斜任意方向都优先进入划选（守卫仅在起手点命中词块时启用，空白处/标题栏保留系统原生拖动与弹簧）；未选中词块背景改为固定不透明色，消除 medium↔large 插值时的灰白闪烁。v3.1（build 20）：大爆炸弹窗标题栏切档改回系统 `UISheetPresentationController` 原生拖动手势（跟手拖拽、按松手速度吸附、系统弹簧阻尼、高度/两侧留白/圆角连续插值，不再手写 `animateChanges` 松手硬切）；词块布局加宽度守卫避免跟手拖拽期间高频布局掉帧。v3.1（build 19）：大爆炸弹窗「大爆炸 / 复制」作为固定顶部导航栏独立于词块渐隐之外，词块区加顶部过渡留白（首行默认不被渐隐压住，只有滚入渐隐带的文字才淡出）；弹窗最大档位改用系统内置 `.large()`，拉大时高度、两侧留白与圆角连续插值，切档动画同事务刷新内容布局。v3.1（build 18）：大爆炸弹窗词块区边缘柔和过渡改为固定渐隐（内容未填满半屏时上滑也有上下边缘模糊过渡，不再依赖内容可滚才出现）；v3.1（build 17）：右下角按钮高度修正（不再双重上移，键盘升起时贴在键盘右上方 18pt）；词块框缩小变窄扁（单字约 29×30pt 近窄正方形）；划选改为按起手词状态添加/取消（划到已选词重合保持选中，起点已选才取消）。v3.1（build 16）：大爆炸弹窗内容区下拉不再带动面板（词块滚动视图上挂 `ContentVerticalDragBlock` 手势拦截器，压掉系统 sheet 的阻尼拖动；滚动/到顶回弹/划选/点按照常）；右下角按钮键盘态切换为「收起键盘」图标，点击收键盘，键盘收起恢复「大爆炸」图标。v3.1（build 15）：右下角改为圆形悬浮「大爆炸」按钮（随键盘上移/收起回位）；去掉「复制 / 保存文件」按钮及 `fileExporter`/`ExportDocument`/`FolderSaver` 导出功能。大爆炸弹窗加 `isModalInPresentation = true`（仅标题栏可切档，其它区域上下拖不关闭、不带走窗口），内容区 `alwaysBounceVertical = true` 让滚到顶的下拉由滚动视图自己回弹；点按改为独立 `UITapGestureRecognizer`（pan 需位移才识别，纯点按原来拿不到 .ended），点已选词即取消、点未选词即选中；划选路径 XOR 基线、回划取消保持不变。v3.1（build 14）：大爆炸弹窗期间锁定正文键盘（点弹窗外正文不会呼出键盘、点外部直接关闭）；只允许从顶部标题栏（「大爆炸」/「复制」一行）拖动面板，其他区域拖动不会拉动弹窗；词块支持点按取消选中、回划取消已选词（路径 XOR 基线）。v3.1（build 13）：取消首页历史前缀（去掉全部历史 UI 与手势，首页只剩正文），历史改为 App 文件夹里的 TXT 文件（`历史-YYYYMMDD-HHmmss.txt`），最多 10 条、超出自动删最旧；旧 `history.txt` 迁移为历史 TXT，移除旧 `Snapshots/` 快照机制；大爆炸参考系统原生弹窗：去掉 grabber 横条（`prefersGrabberVisible = false`）、不覆写圆角、不铺不透明底色盖住系统 sheet 材质、最大档位直接用系统 `maximumDetentValue` 贴顶；词块滚动区边缘柔化只在还有内容可滚的一侧出现（滚到顶/底自动收起）；大爆炸划选/冻结滚动逻辑固化，不再改动。
v3.0（build 12）：历史默认完全隐藏（修复重新灌入文本时 contentOffset 被重置到顶部导致露出历史），下拉/上滑时按露出比例动态渐变历史颜色，历史按时间从旧到新排在正文上方；大爆炸顶部横条改为自绘官方尺寸胶囊（40×5），划选时冻结滚动、支持拖到任意方向连续扩选，抬手后恢复滚动且保留已选文字（小幅误触不再取消选中）。\nv2.9（build 11）：修复点击大爆炸闪退（不再覆盖 UIScrollView 的 pan 手势 delegate，也不再与系统 sheet 建立失败要求）；修复词块区上下滚动（contentView 去掉 contentLayoutGuide 约束，改手动 frame + contentSize）；历史平时完全藏在正文上方（短文本补底部滚动余量，不再被夹回顶部露出来），历史块上方加 12 行「虚空」留白，下拉先拉出历史、再拉出空白，松手用 UIScrollView 原生 `targetContentOffset` 吸附并 rigid 震动（展开后可自由滚动阅读历史，正文区惯性不会滑进历史）；修正历史/正文首行对齐与状态栏安全区位移的重复补偿；去掉编辑菜单「更多」分组，恢复系统默认菜单；修复大爆炸下滑关闭后无法再次打开（presentationController delegate 改到 viewDidAppear 再挂），细滚动条改回右侧。
v2.8（build 10）：历史页取消——历史记录改为「正文上方的只读前缀」，最多 3 条，在首页往下拉就从顶部实时滑出（由浅变深、过 60pt 轻震、松手按露出比例吸附并 rigid 震动）；顶部/底部边缘渐隐柔化保持不变；大爆炸弹窗保持系统原生 sheet，修复词块区上下滑动被 sheet 拖动抢走的问题（scrollView pan 要求 sheet pan 先失败）。
v2.7（build 9）：大爆炸弹窗改用系统原生 `UISheetPresentationController`（与「文件」App 同款原生 sheet）：半屏 / 全屏两档（自定义 0.52 与近全屏）、半屏不变暗、系统 grabber 跟手拖动与惯性吸附、圆角 34pt、背景缩放变暗；内容区仍支持点按 / 横向划动逐词选中，细滚动条保留。
v2.6（build 8）：首页下拉改为交互式预览——下拉时下面的历史页实时露出（卡片层次、圆角、阴影随进度变化），松手按进度 + 速度吸附或弹回；大爆炸词块区改为原生 UIScrollView + 自绘划选手势：点按选词、横向划动逐词加选（不再被系统滚动抢走），并修复面板上拉抖动与词块样式。

v2.5（build 7）：历史页改为尾部上拉返回；大爆炸恒炸全文并在打开前清选区、收键盘；面板拖动改为 offset 平移（消除上下抖动），grabber 按系统 sheet 规范（36×5、44pt 热区、点按切换 detent）；取消自定义长按、恢复系统选字；页面切换加弹簧「跳跃」转场；键盘上方三枚胶囊工具栏。

v2.4（build 6）：状态栏/底部横条改为「渐隐蒙版」确定性淡出（不再依赖 iOS 26 无栏失效的 ScrollEdgeEffect）；长按拖动选字修复手势并发；大爆炸覆盖层铺满整屏并补出现动画。

v2.3（build 5）：正文铺满整屏并用渐隐蒙版做上下边缘柔和过渡（不再被状态栏/底部横条硬切半行）；长按选中词并可继续滑动扩选；大爆炸改为自定义底部面板，仅顶部横条可拖动，滚动条改为自绘细条；版本 2.3 build 5。

## 目录

```
MinimalTXT/
  App/          入口、根视图（仅首页）、AppDelegate、从文件打开
  Core/         文稿与落盘（NoteStore）、导入入口（ImportInbox）
  Editor/       UITextView 封装、状态栏模糊层、自定义编辑菜单
  Tokenizer/    jieba 词典分词（BigBang 切词 + JiebaTokenizer）
  UI/           大爆炸 sheet、流式布局、toast
  Resources/    图标、颜色、dict.txt（约 1.8MB）
Config/Info.plist
MinimalTXT.xcodeproj
```

## 构建

只有手动触发，不会自动构建：

GitHub → Actions → **Build Unsigned IPA** → Run workflow

产物为 `MinimalTXT-unsigned.ipa`（未签名，需要自己签）。

## 已知取舍

见 `docs/ARCHITECTURE.md`。
