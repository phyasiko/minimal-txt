# 项目上下文与复盘准则（落纸 / MinimalTXT）

> 本文件给「轮转后的新会话」当启动 prompt 用：先读这里，再动手。
> 每次出现失误、踩坑、或得到用户纠正，都往本文件补一条，不要新建文件、不要另起一套。
> 最后更新：2026-12-23

---

## 一、项目一句话

「落纸」是一个极简 iOS 文本 App：打开即读剪贴板、整页替换、无按钮无导航栏；界面只保留首页，历史改为 App 文件夹里的 TXT 文件（最多 10 条）。大爆炸划选逻辑已固化，不要随意改动。
GitHub 仓库：`phyasiko/minimal-txt`；工程名 `MinimalTXT`；Bundle ID `com.phyasiko.minimaltxt`；
当前版本 `3.1 (build 23)`，显示名 `落纸`。

---

## 二、用户已确认的真实需求（按优先级，别记错）

1. **整页替换**：点进去直接读取剪贴板内容，自动替换整页；不追加、不加时间戳、不加任何装饰。界面只保留首页（不要历史页、不要首页历史前缀），旧页存成 App 文件夹里的 TXT（`历史-时间戳.txt`），最多 10 条、超出删最旧。
2. **菜单极简**：分享/选字菜单里的简⇄繁、学习、自动填充、查询、翻译、搜索网页、共享等系统项全部不要；只留系统默认的拷贝/剪切/粘贴/全选，不加「更多」分组（v3.1 build 15 起不再有「存到文件夹」）。
3. **手感**：历史页下拉要 Q 弹、有阻力、适中不弱的系统震动；历史页是整页替换，不是抽屉/浮层。
4. **规范（最高准则）**：**这个软件的设定参考苹果官方的以及苹果官方推荐**（用户明确要求记入准则）。以 Apple 官方 Human Interface Guidelines 与官方推荐 API / 生命周期用法为准（developer.apple.com），做修改前先对照官方依据；优先用系统提供的 API 与默认动画/手势，不自写替代方案；若通用建议与用户已确认的真实需求冲突，以用户确认为准并在文档说明取舍。
5. **交付方式**：只有成员明确说「推送/编译/构建」才 push 并触发 Actions；同批改动一次 commit、一次 push、一次构建。
6. **沟通风格**：用户要求「少废话、不要浪费多余 token」；问问题时只回「好」，让他指示再思考。
7. **大爆炸弹窗期间**：App 进后台或被关闭时弹窗自动关闭（build 22；官方依据：[UIScene.didEnterBackgroundNotification](https://developer.apple.com/cn/documentation/uikit/uiscene/didenterbackgroundnotification) 要求返回前「清理场景的用户界面」，随后 UIKit 拍摄 App 切换器快照；[ScenePhase](https://developer.apple.com/cn/documentation/swiftui/scenephase) 官方示例在 `.background` 做清理；[dismiss(animated:completion:)](https://developer.apple.com/cn/documentation/uikit/uiviewcontroller/dismiss(animated:completion:)) 由呈现控制器处理关闭、completion 在 `viewDidDisappear` 后调用）；点面板外正文不能呼出键盘（锁定编辑器输入/选区，点外部直接关闭弹窗）；只有顶部标题栏（「大爆炸」/「复制」那一行）可拖动（交还系统原生 sheet 手势），其它区域不能拖动、点外部关闭；词块支持点按 toggle、词块起手任意方向划选（build 21）、按起手词状态决定添加/取消并支持回划恢复（build 17 起）。

> 注：用户曾说「账号这个软件名字也要升级了」，实际按**软件显示名**升级为「落纸」处理，未改任何账号字段；若再提「账号」另指，需先确认。

---

## 三、项目结构与关键文件

| 路径 | 作用 | 注意点 |
|---|---|---|
| `Config/Info.plist` | `CFBundleDisplayName=落纸`；`LSHandlerRank=Owner` 支持直接打开 .txt | 显示名改这里 |
| `MinimalTXT/Core/Brand.swift` | `Brand.displayName = "落纸"` | 显示名集中定义 |
| `MinimalTXT/Core/NoteStore.swift` | 当前页、剪贴板收录、落盘、历史 TXT（最多 10 条）、迁移 | `replaceCurrent` 是整页替换入口；`lastChangeCount` 防自收 |
| `MinimalTXT/Editor/EditorView.swift` | `UITextView` 封装（只显示当前页）、边缘渐隐、弹窗期间键盘锁 | 见第五节踩坑；已无键盘三胶囊、**已无历史下拉、无自建遮罩** |
| `MinimalTXT/App/RootView.swift` | 只有首页、右下角圆形悬浮大爆炸按钮（跟随键盘）、减弱动态效果 | 无历史页/转场、无文件导出 |
| `MinimalTXT/UI/BigBangSheet.swift` | 大爆炸系统 sheet（原生跟手拖拽切档、无横条、固定导航栏+词块边缘渐隐、词块点按/划选、`isModalInPresentation` 防下滑关闭） | **划选/冻结滚动逻辑已固化，别改**；只改外观 |
| `.github/workflows/build.yml` | 手动 `workflow_dispatch` 构建，`macos-26-intel`，出 `MinimalTXT-unsigned.ipa` | **打包修补步骤不可删** |
| `docs/ARCHITECTURE.md` | 架构 + Apple 规范对照表 + 自检 | 改架构要同步更新 |
| `README.md` | 产品说明与状态 | 版本号要同步 |
| `docs/LESSONS.md`（本文件） | 复盘准则 + 项目上下文 | 持续追加 |

---

## 四、关键事实（别再搞错）

- **版本**：`MARKETING_VERSION = 3.1`，`CURRENT_PROJECT_VERSION = 23`（Debug/Release 两处都要改，`project.pbxproj` 里 grep 确认两处都变）。
- **部署目标**：`IPHONEOS_DEPLOYMENT_TARGET = 17.0`，`SWIFT_VERSION = 5.0`（不是 Swift 6，无严格并发检查）；用户真机是 **iOS 26**。
- **构建**：GitHub Actions 只有手动触发；`workflow_dispatch`；runner `macos-26-intel`；产物名 `MinimalTXT-unsigned-ipa`（未签名）。Archive 步骤必须带 `CODE_SIGNING_ALLOWED=NO` 等参数，打包修补步骤不可删。
- **认证**：项目资产（网盘 `tdrive`，`ICLKbuSEDZFD`）里找 `github_pat`（目前 `WBDMTKotYuJl`，另有旧一份 `eQbGMiyGTrKJ`），用 tdrive 下载接口拿临时 URL → `curl` 到 600 权限临时文件 `/tmp/.ghpat_jf9` → `GH_TOKEN=$(tr -d '\r\n' < 文件)`，同一条命令里 `export GH_TOKEN` 后执行 `gh`/`git`，**用完立即 `rm`**。验身份 `gh api user` 期望 `login=phyasiko` / `id=67096561`。**绝不打印、不落仓库、不进日志、不用 `set -x`**。
- **推送**：`git -c credential.helper='!f() { echo username=x-access-token; echo "password=${GH_TOKEN}"; }; f' push origin main`（内联 helper，不写 `.git/config`）。触发：`gh workflow run build.yml --repo phyasiko/minimal-txt --ref main`，随后 `gh run list` 取 run id。
- **产物交付**：`gh run download <id>` 后复制到 `/workspace/落纸-vX.Y-buildN-unsigned.ipa`，校验 SHA256 与 Info.plist 版本，用 present_files 交付。
- **已知结果**：
  - 成功：`51304362448`（v2.0）、`51310443308`（v2.1）、`51321493261`（v2.5 build 7，commit `87c1ee5`）、`51326307549`（v2.7 build 9，commit `99f2315`）、`51331577548`（v2.8 build 10，commit `e2a16c9`，产物 `/workspace/落纸-v2.8-build10-unsigned.ipa`，SHA256 `8fc963a3...`）、`51335975892`（v2.9 build 11，commit `bd16693`，产物 `/workspace/落纸-v2.9-build11-unsigned.ipa`，SHA256 `08277eb6...`）、`51338663319`（v3.0 build 12，commit `c87e6f3`，产物 `/workspace/落纸-v3.0-build12-unsigned.ipa`，SHA256 `3b61aa29...`）；
    - `51349239269`（v3.1 build 14，commit `300fd22`，产物 `/workspace/落纸-v3.1-build14-unsigned.ipa`，SHA256 `4f69362a6261b45b8a87551010a2fc9da9068aaa839d8314746e0328e9e4cf17`，965871 字节）；
    - `51354300184`（v3.1 build 15，commit `86ce057`，产物 `/workspace/落纸-v3.1-build15-unsigned.ipa`，SHA256 `968c406e817b95482e228b31370f5b4902699de9520dc232348db16530a88181`，956016 字节，3.1 build 15，arm64，unzip -t 通过）；
    - `51358360698`（v3.1 build 16 首次，commit `bf2e91e`，失败：`BigBangSheet.swift:420:5 error: overriding declaration requires an 'override' keyword`，`ContentVerticalDragBlock.init()` 需 `override init()`）；
    - `51358948212`（v3.1 build 16，commit `2fa99c7`，产物 `/workspace/落纸-v3.1-build16-unsigned.ipa`，SHA256 `4bb01e787c7b248d5d7a1e6da87cf3241a9c4bc375bc82ba3a73e0066fcd162b`，959619 字节，3.1 build 16，arm64，unzip -t 通过）；
    - `51521832760`（v3.1 build 23，恢复词块文字动态语义色 + 深浅自适应不透明动态背景防切档闪烁；commit `6d9c18b`，构建 2m31s（中途一次 502 由 watch 重试恢复），产物 `/workspace/落纸-v3.1-build23-unsigned.ipa`，SHA256 `b4f3ba057325d311dac1912c45f67cbdeca22d1c551ecfb3a28aa21cf55b8031`，957998 字节，3.1 build 23，arm64，unzip -t 通过）；
    - `51520753883`（v3.1 build 22，含 build 21 词块起手任意方向划选 + 固定背景消闪烁、后台自动关大爆炸弹窗及 Apple 官方准则；commit `7a95bfb`，构建 1m36s，产物 `/workspace/落纸-v3.1-build22-unsigned.ipa`，SHA256 `1172a10ba5dc7bc1fc846d1375a999825d6101adf7593bdb5d3791bb85717bf7`，958038 字节，3.1 build 22，arm64，unzip -t 通过）；
    - `51518336847`（v3.1 build 20，按 HIG Sheets/Detents 把标题栏切档交还系统原生拖动手势与弹簧吸附；commit `b40bcd5`，构建 1m27s，产物 `/workspace/落纸-v3.1-build20-unsigned.ipa`，SHA256 `114c907bceadabdb38341a0620e974b9b10fa46fbb85a46fc475359d4c2cf4e0`，957152 字节，3.1 build 20，arm64，unzip -t 通过）；
    - `51367129282`（v3.1 build 19，标题栏独立于文字渐隐 + 内置 `.large()` 切档连续插值；commit `b7c0d2f`，job 构建 1m51s（runner 排队约 5 分钟），产物 `/workspace/落纸-v3.1-build19-unsigned.ipa`，SHA256 `db4d132128dba4485cd888dafc4a5d103d6f85ec28f89f2baefe7328a0b90aba`，958970 字节，3.1 build 19，arm64，unzip -t 通过）；
    - `51363586530`（v3.1 build 18，包含 build 17 全部改动 + build 18 边缘固定渐隐；commit `88db80f`，产物 `/workspace/落纸-v3.1-build18-unsigned.ipa`，SHA256 `4b138c2a70dfe31e47f809d316536b33e8565ffcf0a67b8465aa288b830d49da`，958753 字节，3.1 build 18，arm64，unzip -t 通过）；
  - 失败（已修）：`51309041830`（v2.1 初版，`extra argument 'height' in call`）、`51324775535`（v2.7 build 9 初版，commit `b70fc4a`，4 个编译错误，见第五点五 B 类）。

---

## 五、复盘：我犯过的错与以后必须遵守的准则

> 每条格式：**现象 / 根因 / 准则**。新教训直接往这里加。

### 1. 只在「流转待办」上猜需求，没拿到对话原文就动手
- **现象**：第一轮只看到待办摘要「读取剪贴板内容」，就交付了旧版 IPA，方向与用户真实三条要求相反。
- **根因**：把间接摘要当成了原始需求；没主动索取/解析对话原文。
- **准则**：需求来源必须是用户原文（或可核验的记录）；只有摘要时，先说明"我只能推断"，并明确请用户给原文；绝不把推断当结论。
- **纠偏**：用户给分享链接 → 解析 `conversation-data.json` → 逐条还原三条要求 + 截图，才真正对齐。

### 2. 用「静态语法解析通过」当成「能编译」
- **现象**：`swiftc -parse` 全绿，但 Archive 报 `EditorView.swift:39:76 error: extra argument 'height' in call`，整个构建挂掉。
- **根因**：`-parse` 只查语法不查类型/API；SwiftUI 重载签名错误只有真正 type-check 才暴露。我写了 SwiftUI 不存在的 `.frame(maxWidth: .infinity, height:)` 重载。
- **准则**：
  - SwiftUI `.frame` 没有 `maxWidth:`+`height:` 混合重载；只能 `(minWidth:idealWidth:maxWidth:minHeight:idealHeight:maxHeight:alignment:)`，或单独 `.frame(height:)` / `.frame(width:)`。
  - 任何「新增/修改 API 调用」必须核对 Apple 文档签名或 SDK，不凭印象写重载。
  - 本地无法编译时，把「未通过类型检查」如实写进风险，不要用 parse 通过代替编译通过。
  - 用户最反感「一来就 Action 编译不过」——宁可少改、稳改。

### 3. 用了不存在的 `UIAction.Identifier.copy/.cut/.select/.selectAll`
- **现象**：初版菜单白名单写成 `Set<UIAction.Identifier> = [.copy, .cut, .paste, .select, .selectAll]`，必挂编译。
- **根因**：Apple 公开的 `UIAction.Identifier` 只有 `paste*` / `newFromPasteboard` 系列，其余不存在。
- **准则**：不要假设系统枚举里有「看起来该有」的成员；先查文档列出真实 API 再写。需要标准编辑动作时，用 `UIApplication.shared.sendAction` 派发 `UIResponderStandardEditActions` 的选择器（`copy:` / `cut:` / `paste:` / `selectAll:`）。

### 4. 自建「拷贝/剪切」后没有同步 `changeCount`，导致自收录
- **现象**：菜单拷贝后下次进前台，刚复制的内容被当成新剪贴板，整页替换。
- **根因**：系统菜单写剪贴板会改 `changeCount`，而 `lastChangeCount` 没同步。
- **准则**：任何「自己写剪贴板」的路径（`copyToPasteboard`、菜单拷贝/剪切、大爆炸复制）之后都要同步 `lastChangeCount`；读剪贴板只有 `active`/`onAppear` 两个入口，避免重复触发。

### 5. 注释里写了错误的系统行为假设
- **现象**：代码注释写「滚动时从系统自带的模糊边缘滑过——我们不额外画遮罩」，但纯 `UITextView` 不会自动生成顶部模糊，结果文字被状态栏硬切一半/与时间重叠。
- **根因**：没验证就写了个"系统会自动帮我"的假设。
- **准则**：不要依赖未经验证的系统隐式行为；不成立就自己补——但 iOS 26 有系统级方案 `UIScrollEdgeEffect` 时就用系统的，别再自建毛玻璃（见第 12 条）。
- **官方依据**：Apple HIG《状态栏》要求模糊状态栏底下内容；`UIVisualEffectView` 的 alpha 不能 < 1（否则模糊失效）。

### 6. 历史页顶部空白重复叠加、手势与滚动冲突、转场方向反了
- **现象**：顶格空白约 122pt；长文一滚就跳回首页；下拉出历史的动画方向与手势相反。
- **根因**：`ScrollView` 已自带安全区，又 `.padding(.top, insetTop + 54)` 重复加了 54pt；`simultaneousGesture` 对任何 `translation.height < -50` 都触发返回；`.move(edge: .top)` 与下拉方向相反。
- **准则**：
  - 安全区只算一次，不重复加。
  - 返回手势只在「已滚到顶 + 向下拉」触发（用 `PreferenceKey` 读内容顶部位置判到顶），长文滚动阅读绝不误触。
  - 转场方向必须与手势一致（下拉出 → 从下方顶入）。

### 7. 触感用 `.medium` 不够干脆，且生成器可能首次延迟
- **现象**：震动弱、不干脆；临时创建生成器 `prepare()` 后即释放。
- **根因**：`.medium` 是中等质量碰撞偏软；一次性生成器预热无效。
- **准则**：
  - 想要"干脆但不过强"用 `.rigid`（刚性、少量压缩，iOS 13+）。
  - 生成器复用实例并 `prepare()` 预热，在 `scrollViewWillBeginDragging` 里预热。
  - 半程提示每次拖拽只触发一次（`didArmHistoryFeedback`），未达阈值松手复位。
  - 官方依据：HIG《提供触感反馈》——impact 是"视图卡入到位"的物理隐喻，按质量选样式，勿过度使用。

### 8. 改代码没同步文档/版本/显示名
- **现象**：多次需要补 `README.md`、`docs/ARCHITECTURE.md`、`MARKETING_VERSION`、`CFBundleDisplayName`。
- **准则**：每次改动结束前做收尾清单：代码 → 语法/类型自检 → 文档同步 → 版本/显示名（用户要求时）→ 敏感扫描 → 再提交。提交信息中文带 `fix:` / `feat:` / `docs:` 前缀。

### 9. 敏感信息扫描误报（把代码标识符当凭据）
- **现象**：`git diff | grep token` 命中 `scrollToken`、`Tokenizer` 等。
- **准则**：只按真实凭据形态匹配（`github_pat_`、`ghp_`、私钥头等）；不因为命中 `token` 字样就惊慌；PAT 只在内存变量里用、用完删临时文件。

### 10. 流程纪律（反复用到的硬规则）
- 失败才拉日志，且只拉失败步骤最后 100～150 行；定位后修一次再重推，不盲目重试。
- 触发后只登记一次（run id + 时间），告诉用户"已推送、run id、预计时长、完成后主动回报"，**后台 `gh run watch --interval 10 --exit-status` 等，不前台 sleep、不反复轮询**。
- 成功只做最小校验：产物大小、关键标识/版本、主程序与 dict.txt 完整，三项足够。
- 未签名产物需用户自行签名，必须写在风险里。
- 真机无法验证的手感/震动/菜单形态，要明确标注"沙箱无法真机验证，需真机确认"，不能把推测说成结论。

---

### 11. 用 iOS 27 才有的 SwiftUI 新协议（`WritableDocument`）——部署目标 17.0，必挂
- **现象**：为了做「存到文件夹」写了 `struct ExportDocument: WritableDocument` + `FileWrapperDocumentWriter`，看似对。
- **根因**：`WritableDocument` / `FileWrapperDocumentWriter` 是 **iOS 27.0+** 的协议（Apple 文档明确标注 iOS 27 Beta），`@available` 没有包住类型声明本身，iOS 17 部署目标的 SDK 直接报「cannot find type」。
- **准则**：引入任何 SwiftUI 协议/类型前先查**最低可用版本**，与 `IPHONEOS_DEPLOYMENT_TARGET` 对齐；iOS 17 用 `FileDocument`（iOS 14+）或 `ReferenceFileDocument` + 旧 `fileExporter(document:contentType:defaultFilename:onCompletion:)`。
- **正确写法**：`struct ExportDocument: FileDocument { static var readableContentTypes; static var writableContentTypes; init(configuration: ReadConfiguration) throws; func fileWrapper(configuration:) throws -> FileWrapper }`。
- **API 查证**：Apple 文档「WritableDocument」「FileDocument」「fileExporter(...)」「UIScrollEdgeEffect」逐个核对版本号，别凭手感。

### 12. 自建毛玻璃盖在正文上 ⇒ 「文字滑到一半就消失」
- **现象**：v2.1 的 `TopBlurBar`（`UIVisualEffectView(.systemUltraThinMaterial)` 常驻覆盖状态栏区域）导致正文上滑时整块文字变模糊/消失，用户两次反馈「有遮罩、滑不到状态栏」。
- **根因**：毛玻璃是**压在文字上面**的一层不透明材质，文字不是在它下面滑过，而是被它吃掉；`UIVisualEffectView` 的 alpha 也不能 < 1（否则模糊失效）。并且 `TopBlurBar` 用 `GeometryReader` 取 `safeAreaInsets.top` 的高度，在非安全区坐标系里可能取到 0 或异常值。
- **准则**：**明确禁止**再叠任何自建遮罩——用系统 `UIScrollEdgeEffect`（`textView.topEdgeEffect.style = .soft`，iOS 26.0+）才是 HIG 说的「滚动边缘效果」。
- **用户设备是 iOS 26**，可以直接用 iOS 26 的 API，不必为了「兼容 15~25」写降级分支；`if #available(iOS 26.0, *)` 只为编译安全保留，旧系统路径留空即可。

### 13. `UIMenu(title: "", children:)` 空标题 → 展开项变成空项、箭头消失
- **现象**：二级菜单的展开箭头不见了，点开是一个空白的项。
- **根因**：空标题的 `UIMenu` 会被系统当作「内联分组（inline group）」渲染，不画标题也不画 ›；必须给非空 `title` 才会渲染为可展开子菜单。
- **准则**：嵌套子菜单必须 `UIMenu(title: "更多", ...)`；同时核对 `UIMenu(title:image:identifier:options:children:)` 这个签名（iOS 14+）。
- **教训**：菜单外观问题不能靠「逻辑上应该没问题」推断，要对照 `UIMenu` 的渲染规则。

### 14. 长按不选字呼不出菜单：`characterRange(at:) != nil` 直接 return 把事件交回系统
- **现象**：只有在空白区域长按才出菜单，按住文字必须先选字。
- **根因**：`handleLongPress` 里判断「点中有文字」就 `return`，交给系统长按（系统长按要求选字、且菜单不是我们的）。
- **准则**：自定义 `UILongPressGestureRecognizer` 的 `handleLongPress` 不该有任何「交回系统」的分支；落光标（`closestPosition` + 非空 range）后直接 `editMenuInteraction.presentEditMenu(with:)`；`shouldBeRequiredToFailBy` 返回 `false` 让自定义手势优先于系统长按（`UIGestureRecognizerDelegate`）。

### 15. 历史页返回手势用 SwiftUI `DragGesture` 猜方向 ⇒ 方向错、长文误触
- **现象**：从历史页往下滑无法回首页（只能继续往下滑），过渡动画也看不到。
- **根因**：`simultaneousGesture(DragGesture)` 的 `translation.height` 是整个手势的位移，与「是否已滚到顶」无关；长文一滚就误触；用 `restTop` 基准 + 阈值判断也依然不可靠（SwiftUI 的 ScrollView 不暴露 contentOffset）。
- **准则**：需要「过冲量」判定（pull-to-dismiss / pull-to-refresh）时**用 `UIScrollView`（UITextView 即 UIScrollView）**：`overscroll = -adjustedContentInset.top - contentOffset.y`，配合 `scrollViewDidScroll` 与 `scrollViewDidEndDragging` 拿「已到顶 + 继续下拉」与「松手时刻」；不要用 SwiftUI `DragGesture` 的 `translation` 猜。
- **附带**：转场动画必须绑在**容器**上（`Group { ... }.animation(_, value:)` / `.transition` + withAnimation），只写 `.transition` 不写驱动动画基本看不见。

### 16. 「选一次目录后静默写入」的文件夹书签方案在真机闪退
- **现象**：点「存入文件夹」直接闪退。
- **根因**：`fileImporter(.folder)` + `bookmarkData(options: .minimalBookmark)` + `URL(resolvingBookmarkData:)` 在 iOS 上的 security-scoped 语义脆弱（不先 `startAccessingSecurityScopedResource` 就建 bookmark、`.minimalBookmark` 只能生效一次、解析后 `startAccessing` 返回 false 等）；`FolderSaver.write` 的 stale 处理与 `FileManager` 目录访问也有陷阱。
- **准则**：不要自己造「记住文件夹、静默写入」的机制；直接用系统 `fileExporter` + `FileDocument`，让用户每次明确选择保存位置。真机闪退优先怀疑越权访问与 security-scoped bookmark 的误用。

### 17. 写系统级 UI 前，先问「苹果原生 App 会怎么做」
- **背景**：用户明确要求「假装这个软件是苹果的原生软件」——苹果会考虑到的都要考虑到。
- **准则**：改任何交互前先对照原生 App（备忘录、信息、文件）在同一场景下的行为：
  - 无选区时「拷贝 / 剪切」是灰的，剪贴板没字时「粘贴」是灰的，空文档「全选」是灰的（`UIAction.attributes: .disabled`），不是「点了没反应」；
  - 状态栏边缘走系统滚动边缘效果 `UIScrollEdgeEffect(.soft)`，不自己画遮罩；
  - 保存文件走系统文件选择器 `fileExporter`，给 `fileDialogDefaultDirectory` 一个落点，`onCancellation` 静默（取消不是错误）；
  - 应用要能被文件 App 看到，得加 `UIFileSharingEnabled`（配合 `LSSupportsOpeningDocumentsInPlace`）；
  - 系统本地化的词（拷贝/剪切/粘贴/全选）不要用 `String(localized: "Copy")` 去查——没有 `Localizable.strings` 就查不到，会直接显示英文。
- **用户设备是 iOS 26**：可以直接用 iOS 26 的 API，不要为「兼容 15~25」写降级分支。

### 18. iOS 26 的 `UIScrollEdgeEffect` 没有栏就不渲染，会退化成硬切半行
- **现象**：设了 `textView.topEdgeEffect.style = .soft`，真机仍看到文字在状态栏下被硬切半行。
- **根因**：iOS 26 的滚动边缘效果是「固定控件/栏」与滚动内容之间的过渡（Apple 文档：between pinned controls and scrolling content）；无导航栏/Tab 栏的纯滚动页没有可依附的 bar，效果不生效。加上 SwiftUI 默认把 `UIViewRepresentable` 布在安全区内，文字只在安全区边界被硬裁。
- **准则**：无栏页面不要指望 `topEdgeEffect`；做法是让 `UITextView` 铺满整屏（`.ignoresSafeArea(.container, edges: [.top, .bottom])`）、`contentInsetAdjustmentBehavior = .never` 手动按窗口安全区设 `contentInset`，再用 `CAGradientLayer` 做上下渐隐蒙版（`layer.mask`，frame 用 `bounds` 抵消滚动位移）。
- **坑**：手动改 `contentInset` 不会自动挪 `contentOffset`，停在顶部时要同步 `contentOffset.y = -contentInset.top`，否则首行顶进状态栏。

### 19. 手动改 `contentInset` 后 contentOffset 不同步
- 同上：`wasAtTop = contentOffset.y <= -old.top + 1` 判断后把新偏移对齐。回顶按钮的 `setContentOffset(.zero)` 也是错的，应是 `-adjustedContentInset.top`。

### 20. 自定义长按吞掉系统手势 ⇒ 按住滑动选字失效
- **现象**：长按能出菜单，但按住不放继续滑动无法选中后面/前面的文字。
- **根因**：自定义 `UILongPressGestureRecognizer` 在 `.began` 只落光标并弹菜单，不处理 `.changed`，把系统自带的「长按 + 拖动选字」覆盖住了。
- **准则**：`.began` 先选中落点下的词（`tokenizer.rangeEnclosingPosition(..., .word)`）并记锚点；`.changed` 位移超过 16pt 时 `dismissMenu()` 并用 `textRange(from:to:)` 扩选（注意按 `compare` 排先后）；`.ended` 若有选区再按选区位置 `presentEditMenu`。弹菜单延后 0.08s，若已进入拖选则不弹。

### 21.（已推翻，见第 31 条）系统 `.sheet` 任意位置可拖动 ⇒ 误触；自绘面板只让顶条拖动
> ⚠️ 此条已被第 31 条推翻：用户明确要求用苹果原生弹窗（与「文件」App 一致），大爆炸已改用 `UISheetPresentationController`，不再自绘。保留此条只为记录当时的原因。
- **现象**：大爆炸面板里点词/滑动时整块面板被拖走，误操作。
- **根因**：SwiftUI `.sheet` 的 detent 拖动不接受「仅手柄」限制，内容区非滚动部分随便拖都会移动面板。
- **准则**：需要严格限定拖动区域时，不用系统 sheet，自己写底部面板覆盖层：仅顶部 grabber 上加 `DragGesture`，内容区只负责滚动；`onClose` 只在拖过阈值时调用。
- **滚动条**：系统滚动条粗细不可调，要细要自然就 `.scrollIndicators(.hidden)` 自绘 3pt Capsule，用 PreferenceKey 读 offset/contentHeight 算进度，静止 0.6s 后淡出。

### 22. 用户连着说同一问题三次 ⇒ 先看「他用的是不是最新包」，别急着第 4 次改代码
- **现象**：同一组问题被连续反馈三次，截图时间戳（18:36/18:37/18:55）跨过两次构建（18:51、19:07）。
- **排查顺序**：① 最新 run 的 createdAt 与截图/反馈时间对比；② 本地 commit 与 `origin/main` 是否一致；③ `gh api contents` 对比关键文件 sha 是否等于本地 `git hash-object`。三项都指向「他装的是旧包」时，直接在回复里给出**当前最新包的版本号 + 构建时间 + 改了什么都**，并说明这些改动他还没在真机上看到过。
- **准则**：连续反馈同一问题时，回复里第一句先写清「这是 vX.Y（build N，HH:mm 构建）」；不要用「我已经改了」含糊带过。

### 22b. 主推的 iOS 26 特性可能「对当前页面不适用」
- `UIScrollEdgeEffect` 只服务于「固定栏 + 滚动内容」之间的过渡；无栏纯滚动页要么不渲染，要么回归硬切。
- 这类「文档说有、真机没用」的 API，判断标准是**能不能在没有该结构时退化**，而不是文档里有没有写。
- 最终稳定方案：铺满整屏 + 手动 contentInset + CAGradientLayer 上下渐隐蒙版（`SoftEdgeTextView`），行为确定、不依赖系统版式。

### 22c. 长按 + 拖动选字必须自己实现（系统手势被我覆盖了）
- 自定义 `UILongPressGestureRecognizer` 一旦 `shouldBeRequiredToFailBy` 返回 false，系统那套「长按后拖动扩选」就完全失效。
- 自己实现要点：`.began` 选词 + 记锚点；`.changed` 位移 > 16pt 才进入拖选；`textRange(from:to:)` 前先用 `offset(from:to:)` 判前后（`UITextPosition` 没有 `compare`，`UILongPressGestureRecognizer` 没有 `translation`）；`.ended` 再按选区弹菜单。
- 手势并发：`shouldRecognizeSimultaneouslyWith` 对「滚动 pan」返回 false，避免拖动时被滚动抢走。

### 22d. 覆盖层 `.overlay { ... }` 默认沿安全区，面板会「缩进」
- 底部面板要实现「盖到屏幕底边 + 顶部圆角露出内容」必须 `.ignoresSafeArea()`，否则面板底边会被安全区抬高、圆角上沿也错位。
- 出现/消失动画要在覆盖层容器上 `.animation(_:value:)`，只写 `.transition` 是看不见的。

### 23. 对 `static var` 取地址（`&Coordinator.hostKey`）在 Swift 里编译不过
- `objc_setAssociatedObject(_: UnsafeRawPointer, ...)` 需要 inout 取址，而 Swift 不允许对 `static` 存储属性做 `&`。
- 改法：改成 **实例属性** `private var hostKey: UInt8 = 0`，在实例方法里 `&self.hostKey` 即可（key 的地址只要求“不变且唯一”，实例属性足够，因为每个 bar 各存一份关联对象）。需 `import ObjectiveC`。

### 24. `.disabled(_:)` 会级联到整棵子树，连正在进行的手势也会被打断
- 想表达「拖动面板时内容不接收点击」，写成了 `panel.disabled(abs(dragTranslation) > 2)` —— 结果 grabber 自己也在子树里，位移一超 2pt 就被 disable，拖动直接断掉（用户反馈「拖不动」「抖动」有一部分来自这里）。
- 正确做法：只禁用手势要隔离的那一块（把 `.disabled` 挂在内容区 chipScroll 上），grabber 永远可交互。

### 25. 面板拖动「上下抖动」的根因是每帧重算布局，不是弹簧参数
- 拖动中把 `height` 存在 `@State` 里、每帧 `frame(height:)` → `GeometryReader` → 重算流式布局会形成反馈振荡（视觉上整块面板上下抖）。
- 准则：**拖动期间只改 `offset(y:)` 平移，高度只在松手时切一次**（detent 语义）。grabber 按系统 sheet 规范：36×5pt 胶囊、44pt 热区、点按在 detents 之间切换、VoiceOver 可调。

### 26. 键盘工具栏：`UIInputView(.keyboard)` + `UIHostingController` + 关联对象持有
- `textView.inputAccessoryView = UIInputView(frame:inputViewStyle: .keyboard)`，`allowsSelfSizing = true`；宿主 `UIHostingController` 的 view 加约束铺满；**必须用关联对象持有 host**，否则被释放后工具栏空白。
- 按钮用 `glassEffect(.regular.interactive(), in: .capsule)`（iOS 26）对齐键盘 Liquid Glass；低版本退回 `secondarySystemFill` 胶囊。
- 键盘工具栏上的「保存文件」是异步的：先 `resignFirstResponder()`，等键盘收完（`isExporting` 状态翻转回来）再 `fileExporter`，否则可能遇到 "presentation in progress" 的崩溃。

### 27. 一次切换只震一次：震动入口要唯一
- 手势侧（scrollViewDidEndDragging）与结构侧（dismissHistory）都发了 `rigid`，一次切换震两下。准则：**震动只放一个地方**（本 App 放在 `RootView.dismissHistory()`），手势侧只发过冲过半程的提示性轻震。

### 28. 交互式下拉 = 两页叠放 + 实时位移，不是「松手后才换页」
- 用户要的是「拉下去的瞬间就能看到历史页、还不太清晰」——系统 sheet 的做法：下层页常驻，上层页跟着手指位移（`offset`），下层页随进度轻微缩放；松手按「进度 + 速度」吸附或弹回。
- 实现：`ZStack { 历史页; 当前页.offset(y: pull) }`，`pull` 由 EditorView 的 `scrollViewDidScroll` 里过冲量换算（橡皮筋压缩位移 → 乘 3 还原手指位移），松手在 `scrollViewDidEndDragging` 里用 `panGestureRecognizer.velocity` 决策。
- 不要用 `if/else + .transition(.move)` 冒充：那只有「松手后一次切换」，下拉过程中什么也看不到。

### 29. SwiftUI `ScrollView + onTapGesture` 一旦手指有位移就被系统 pan 判为滚动
- 用户反馈「只能单点，点着滑变成滚动」——`onTapGesture` 与 `UIScrollView` 的 pan 竞争，位移 > 0 就取消点击、交给滚动。
- 解法：词块区改用 UIKit：`UIScrollView` + 自己加 `UIPanGestureRecognizer`（`minimumNumberOfTouches = maximumNumberOfTouches = 1`），
  `gestureRecognizerShouldBegin` 按 `translation` 方向分工——横向划 = 选词，纵向划 = 滚动；
  `shouldRecognizeSimultaneouslyWith` 返回 true 让两者并发。
- 坑：`gestureRecognizerShouldBegin` 的参数是 `UIGestureRecognizer`，**没有 `translation(in:)`**，要先 `as? UIPanGestureRecognizer`（我在本轮就写错了一次，parse 查不出来，靠人工审）。
- 点按与划选要区分：`.began` 只记 anchor，等横向位移 ≥ 6pt 才「进入划选并加选」；松手时若未进入划选态再 toggle —— 不然纵向滚动会误选词。

### 30. 改完 UIKit 视图后要复查「有没有漏掉样式/布局触发」
- `rebuildChipViews()` 重建了 label 却没设颜色 → 第一次渲染词块全无样式；`configure` 里 rebuild 之后要**无条件** `applyPickedStyles()`。
- `setNeedsLayout` 之后 `layoutSubviews` 的 guard 若只看 `width`，bottomInset 变了会被提前 return → 把 bottomInset 也纳入判据。


### 31. 用户要「苹果原生感」的面板 → 别自绘，直接用 `UISheetPresentationController`
- 用户发来「文件」App 半屏卡片视频，明确要「直接调用苹果的原生设计」：自绘 `BigBangOverlay`（`ultraThinMaterial` 面板 + DragGesture 只挂 grabber）再怎么调也做不出系统的惯性、橡胶带、背景缩放变暗、grabber 点按切档位。
- 做法：`UIViewController` 持有 `UIHostingController` 作为内容，`modalPresentationStyle = .pageSheet`，在 init 里配置 `sheetPresentationController`：
  - `detents = [.custom(0.52), .custom(maximumDetentValue - 44)]`（避免 `.medium` 固定 50% 不留顶部安全区）；
  - `selectedDetentIdentifier = medium.identifier`、`largestUndimmedDetentIdentifier = medium.identifier`（半屏不变暗）；
  - `prefersGrabberVisible = true`、`preferredCornerRadius = 34`、`prefersScrollingExpandsWhenScrolledToEdge = false`。
- 自绘 grabber / 背景遮罩 / 拖动 offset 全部删除，别和系统 sheet 叠两层。
- 弹窗入口从 `.overlay` 改为 `host.present(controller, animated: true)`，`host` 用 `connectedScenes → keyWindow → 最上层 presentedViewController` 取；关闭用 `presentationControllerDidDismiss` 与 `dismiss(animated:completion:)` 双保险清 `bangController`。
- 词块区仍保留 UIKit（`ChipBoardView`）：横向划选 vs 纵向滚动的方向分工没变；纵向拖到列表底后 `UIScrollView` 会把手势交给系统 sheet 收缩，这是原生行为。


### 32. SwiftUI struct 不能遵守类协议（`UIAdaptivePresentationControllerDelegate`）
- `extension RootView: UIAdaptivePresentationControllerDelegate` 编译报错：`non-class type 'RootView' cannot conform to class protocol 'UIAdaptivePresentationControllerDelegate' / 'NSObjectProtocol'`。
- 准则：凡是 `NSObjectProtocol` 系协议（`UIGestureRecognizerDelegate`、`UIAdaptivePresentationControllerDelegate`、`UITextViewDelegate` 等），代理必须是一个 `NSObject` 子类；最省事的做法是让承载它的 `UIViewController` 子类自己遵守（`BigBangSheetController: UIViewController, UIAdaptivePresentationControllerDelegate`），不要给 SwiftUI View 加扩展。

### 33. 继承 NSObject 的类实现 `gestureRecognizerShouldBegin` 必须 `override`
- `NSObject` 已声明 `gestureRecognizerShouldBegin(_:)`，在 `UIView` 子类里写同名方法要加 `override`，否则报 `overriding declaration requires an 'override' keyword`；而 `gestureRecognizer(_:shouldRecognizeSimultaneouslyWith:)` 只在 `UIGestureRecognizerDelegate` 扩展里，不需要 override。

### 34. 传给 SwiftUI 内容视图的回调不能是 `let`
- `BigBangSheetContent` 用成员初始化器注入 `onCopy` 后，控制器再 `rootView.onCopy = ...` 会报 `cannot assign to property: 'onCopy' is a 'let' constant`；凡是要在初始化后再接线的回调都声明为 `var`。

## 五点五、编译前自检清单（每次 push + 构建之前必须逐项过）

> 背景：本项目多次出现「本地改完直接推 → Archive 编译失败 → 再修再推」。沙箱里**没有 Swift 编译器**，无法本地 type-check，所以自检必须靠人工条目化核对。
> 规则：**用户说「推送/编译」之后、执行 `git push` 之前**，逐条过下面 A / B / C 三组；本次改动碰到的 API 签名要重新核对，拿不准就查文档或改成保守写法，再推。

### A. 机械项（每次都查）

| # | 检查 | 怎么查 |
|---|---|---|
| A1 | 改动文件括号配平（`()` `[]` `{}`） | 小脚本扫描（忽略字符串内）；不配平绝不推 |
| A2 | 新增/修改文件是否需要动 `project.pbxproj` | 优先修改**已有**.swift 文件，避免改 pbxproj Sources 列表 |
| A3 | `git status` 无敏感文件、临时产物、`.bak` | `git status --short` |
| A4 | 版本号两处一致（Debug / Release） | `grep -c` 计数应为 2 |
| A5 | 文档同步：README / ARCHITECTURE / LESSONS | 至少 README 一行 + ARCHITECTURE 版本 |
| A6 | 凭据扫描只按真实形态（`github_pat_`、`ghp_`、`-----BEGIN`、`sk-`） | 不对 `token`/`secret` 字样误报 |
| A7 | 没有残留死代码引用被删的符号 | `grep -rn "旧类型名"` 必须无结果 |

### B. Swift / UIKit 类型层面的高频坑（每一次都栽在这）

| # | 坑 | 规则 | 本次实例 |
|---|---|---|---|
| B1 | **SwiftUI struct 不能遵守类协议**（`NSObjectProtocol` 系：`UIAdaptivePresentationControllerDelegate`、`UIGestureRecognizerDelegate`、`UITextViewDelegate`、`UIScrollViewDelegate` 等） | 代理必须是 `NSObject` 子类；优先让承载它的 `UIViewController`/`UIView` 子类自己遵守，别给 SwiftUI `View` 加 extension | `extension RootView: UIAdaptivePresentationControllerDelegate` → `non-class type 'RootView' cannot conform to class protocol ...` |
| B2 | **NSObject 继承链上已声明的方法要 `override`** | `UIView`/`UIViewController`/`NSObject` 子类里写 `gestureRecognizerShouldBegin(_:)`、`init(frame:)`、`layoutSubviews()` 等必须 `override`；`UIGestureRecognizerDelegate` 的方法（`shouldRecognizeSimultaneouslyWith`）不需要 | `ChipBoardView` 的 `gestureRecognizerShouldBegin` 需要 `override` |
| B3 | **SwiftUI 内容视图的回调要可变** | 控制器 init 之后才接线的回调一律 `var`，不要 `let` | `rootView.onCopy = ...` → `cannot assign to property: 'onCopy' is a 'let' constant` |
| B4 | **API 签名 / 可用版本** | 写之前对照 Apple 文档：`Detent.custom(identifier:resolver:)`（iOS 16+，闭包返回 `CGFloat?`）、`UIScrollEdgeEffect`（iOS 26）、`WritableDocument`（iOS 27，部署 17 不可用 → 用 `FileDocument`）、`UIAction.Identifier` 只有 `paste*`/`newFromPasteboard` 等 | 第 2、3、11 条 |
| B5 | **`UIGestureRecognizer` 基类没有 `translation(in:)`** | 先 `as? UIPanGestureRecognizer` | 第 29 条 |
| B6 | **`static` 存储属性不能取地址 `&`** | 关联对象 key 用实例属性 | 第 23 条 |
| B7 | **SwiftUI 重载与修饰符** | `.frame` 没有 `(maxWidth:height:)` 混合重载；`.disabled(_:)` 会级联整棵子树打断手势 | 第 2、24 条 |
| B8 | **可空参数** | `fileDialogDefaultDirectory(...)` 入参是 `URL?`，要传非可选；`Detent` 闭包返回 `CGFloat?` 要显式标注 | 第 11 条 + commit `87c1ee5` |
| B9 | **引用类型的持有与清理** | 弹窗控制器放 `@State` 持有；dismiss 回调里置 nil；闭包用 `[weak self]` 防循环 | `bangController` + `BigBangSheetController` 自任代理 |
| B10 | **访问级别** | 被另一文件用的类型不能是 `private`/`fileprivate`，否则 `cannot find type` | `BigBangSheetController` 被 `RootView` 引用，必须 internal |
| B11 | **SwiftUI struct 里不能 `[weak self]`** | `View` 是 struct，`weak` 只能用于 class / 类约束协议；回调改成捕获类成员（如 `store`）或不用 weak，别对着 `self` 写 `[weak self]` | `RootView` 的 `controller.onCopyDone = { [weak self] ... }` → `'weak' may only be applied to class and class-bound protocol types, not 'RootView'` |
| B12 | **不要覆盖 `UIScrollView.panGestureRecognizer.delegate`，也不要对系统 sheet 的 pan 造 failure requirement** | UIScrollView 在系统 sheet 里的 pan delegate 由 UIKit 管理；改成自己的对象 + `shouldBeRequiredToFailBy` 返回 true 会与 sheet 的 pan 形成冲突 → 运行时闪退（v2.8 用户点大爆炸即闪退）。纵向滚不动要查自己的 contentSize，不要动系统手势 | v2.8 崩溃，v2.9 回退 |
| B13 | **`UIScrollView` 用 `contentLayoutGuide` 约束子视图时，内容高度必须由 Auto Layout 能算出** | 子视图若是手动 frame（label 没有约束），contentView 高度被算成 0 → `contentSize` 被重置成 0 → 滚不动。要么全约束，要么全手动：给 scrollView 只约束四边，`contentView.frame` 与 `contentSize` 在 `layoutSubviews` 里设 | 大爆炸词块区 v2.7「上下滑不动」的根因 |
| B14 | **不要在 iOS 26 sheet 里自定义颜色对抗系统材质解析** | 词块/标签一律用系统语义色（`secondarySystemFill` / `.label` / `.secondaryLabel` / `tintColor`）+ `UILabel`：固定 RGB、动态 provider、固定 CGColor、自绘 UIView 均无法保证 medium 档不反色，且越改越偏离系统弹窗观感；按第 59 条以「当作一个系统弹窗」为准 | 第 55 / 57 / 58 / 59 条，build 21～24 连续翻车；build 29/32 仅过渡期用独立不透明背衬并清空 `UILabel` 两层背景，静止态仍纯系统语义色 |

### C. 逻辑层必查（不是编译错，但会被用户打回）

| # | 检查 |
|---|---|
| C1 | 交互与 Apple 原生一致（先问「苹果原生 App 会怎么做」） |
| C2 | 震动只有唯一个入口（一次动作只震一次） |
| C3 | 新 UI 处理「减弱动态效果」（`reduceMotion`） |
| C4 | 可点元素 ≥ 44pt、有 `accessibilityLabel` |
| C5 | 安全区只算一次；要盖到屏幕底边的面板用 `.ignoresSafeArea()` |
| C6 | 系统手势 vs 自定义手势：词块区按起手点 `isOnChip(at:)` 判定（不限方向），别按位移方向分工 |
| C7 | 键盘/文件选择器/弹窗的 present 时机：先 `resignFirstResponder()`，等键盘收完再 present |
| C8 | 大爆炸划选与冻结滚动逻辑已固化：除用户点名外不要改；改外观（grabber、圆角、背景、边缘柔化、滚动条）不碰手势代码 |
| C9 | 弹窗内容不要铺不透明 `systemBackground` 盖住系统 sheet 材质；不显示 grabber 横条（`prefersGrabberVisible = false`，参考图里的系统 sheet 顶部是干净的），也不自绘 |

### D. 推完之后

- 一次 commit、一次 push、一次构建；推送后只登记一次 run id 与触发时间。
- 后台 `gh run watch <id> --interval 15 --exit-status` 等结果；失败只拉失败步骤最后 100–150 行，定位后修**一次**再推。
- 修复后回到本清单：**导致失败的那条补成 B 类新条目**（或给已有条目加实例），再推。

---

### 35. 用户说「取消历史页面、回到首页只留一页」→ 历史记录改成「正文上方的只读前缀」
- 用户原话：取消历史页面，只保留首页；保留 2~3 条历史；在首页往下滑，历史直接从首页上方滑出（像一份长文档里把第一段藏起来、露出第二段第三段）；滑出时有震动、由浅变深；滑出后历史与最新记录都在首页上、历史顶到最上面。
- 实现：**同一个 `UITextView`** 把历史块排在正文前面（`history.map { $0 + "\n\n" }.joined() + text`），前缀只读 + 淡一档颜色，初始 `contentOffset.y = bodyTopOffset`（正文满屏，历史藏在上面）。往下拉就是普通滚动，露出多少实时可见（没有转场动画＝最自然的「长文档」感）。
- `scrollViewDidScroll`：露出 ≥ 60pt 给 `.light`；`scrollViewDidEndDragging`：露出 ≥ 历史高度 45% → 吸附历史顶部（`-inset.top`）+ `.rigid`，否则弹回正文顶部。用 `dragStartedAtBodyTop`（起手点距正文顶部 < 4pt）防止长文滚动误触。
- 只读前缀的保护：`shouldChangeTextIn` 拒绝 `range.location < prefixLength` 的任何编辑；`textViewDidChange` 只取前缀之后的部分写回 `store.text`；**输入过程中不要重套 textStorage 属性**（打断中文输入法组合态）。
- 教训：不要用 SwiftUI 两页 + 转场来「模拟」长文档——用户要的是历史与正文**在同一页上**；`UITextView` 的前缀天然满足「往上滑就是历史」。
- 历史存储：`NoteStore.history: [String]` 最多 3 条，`history.txt` 用 `\u{1F}` 拼接；旧单条文件启动时兼容读成 1 条。

### 36. 系统原生 sheet 里，`UIScrollView` 的纵向滑动会被 sheet 的拖动抢走
- 现象：大爆炸弹窗改成 `UISheetPresentationController` 后，横向划选正常，但词块区**上下滑不动**（纵向 drag 被系统 sheet 的「下拉收面板 / 上拉扩展」接管）。
- 根因：sheet 的 pan 手势与 scrollView 的 `panGestureRecognizer` 竞争；`shouldRecognizeSimultaneouslyWith` 返回 true 只是「允许同时」，并没有让 scrollView 优先。
- 解法：`scrollView.panGestureRecognizer.delegate = self`，并实现
  `gestureRecognizer(_:shouldBeRequiredToFailBy:)`：`gestureRecognizer === scrollView.panGestureRecognizer && other !== selectGesture` 返回 true——让系统 sheet 的 pan 要求 scrollView 先失败；`shouldRecognizeSimultaneouslyWith` 只在 `select` 与 `scrollView.pan` 之间返回 true（保持横向划选并发），其余返回 false。滚到底后 `UIScrollView` 会自己把手势交还 sheet，无需额外处理。
- 教训：系统 sheet + 内部 UIScrollView 的手势冲突，先想「谁应该先失败」（`shouldBeRequiredToFailBy`），别只调 `shouldRecognizeSimultaneouslyWith`。

### 37. 用户在编译后又改需求 → 「除 X 外全部回退到上一版」要区分「回退的提交」与「保留的提交」
- 上一版 = v2.5 build 7（commit `87c1ee5`）。本轮要求：除大爆炸弹窗（v2.7 原生 sheet）外，其余都回退到 v2.5（取消首页下拉预览、恢复 v2.5 的渐隐边缘）。
- 做法：`git show 87c1ee5:<path> > <path>` 把 `RootView.swift`、`EditorView.swift`、`BigBang.swift` 还原到 v2.5；`BigBangSheet.swift` 保留当前（原生 sheet）；`NoteStore.swift` 在 v2.5 基础上改 `history`。
- 回退之后必须重新适配：v2.5 的 `RootView` 调 `BigBangOverlay`/`bangPayload`/`BangAction`，而 `BigBangSheet.swift` 已是 `BigBangSheetController` + `BangAction` 已删 → 必须把 `RootView` 的大爆炸入口重新接到 `presentBigBang(chips:)`（`topViewController()` + `present`），否则编译必挂。
- 教训：`git show old:file > file` 回退后，立刻 `grep -rn "旧类型名"` 找跨文件残留（本轮的 `BigBangOverlay`、`BangAction`、`isShowingHistory`、`previousText`）。

### 38. 「点击大爆炸直接闪退」= v2.8 覆盖了系统 sheet 内 UIScrollView 的 pan delegate
- 现象：v2.7 弹窗正常（只纵向滚不动），v2.8 build 10 一点大爆炸就闪退。
- 根因定位：对比 v2.7→v2.8 的 `BigBangSheet.swift`，只有手势三处改动：`scrollView.panGestureRecognizer.delegate = self`、`shouldBeRequiredToFailBy`、`shouldRecognizeSimultaneouslyWith` 细化。v2.7 已跑过，故锁定手势。恢复 v2.7 手势后，「上下滑不动」的真因其实是 `contentView` 用 `contentLayoutGuide` 约束 + 子视图 frame 布局 → AutoLayout 把 contentView 高度算成 0 → `contentSize = 0`，根本滚不起来，误判为「sheet 抢手势」。
- 教训：怀疑系统手势前，先确认自己的滚动视图 `contentSize` 是否 > bounds（打印/推演约束）。系统控件内部管理的 delegate 不碰；要调关系也只在**自己创建**的手势上做。

### 39. 短文本让「历史藏在正文上方」失效：UIScrollView 会把 contentOffset 夹回内容顶部
- 现象：历史改成正文上方前缀后，正文不足一屏时首页顶部仍露出历史（内容高度 < 视口，`contentOffset` 被 clamp 到内容顶部）。
- 解法：给 `SoftEdgeTextView` 加 `extraBottomInset`，按 `bodyTopOffset + bounds.height - contentHeight` 补底部滚动余量，让 `bodyTopOffset` 始终可达；同步在 `layoutSubviews` 里重算并回位；往上滚出正文/未拉满松手由 `clampScrollToReadingRange` 弹回；可见高度计算要排除这段余量。
- 历史块前加 12 行空行当「虚空」留白（`historySpacerLines`），`historyTopOffset` 要减去留白高度（停靠位），`historyHeight = bodyTopOffset - historyTopOffset`。
- 吸附改用 UIKit 弹簧 `UIView.animate(...usingSpringWithDamping:)`（SwiftUI `withAnimation` 对 `setContentOffset(animated:)` 不起作用）。

### 40. `presentationController` 在 present 之前是 nil：下滑关闭的回调根本没挂上
- 现象：大爆炸弹窗用户下滑关掉后，再点大爆炸没反应（`guard bangController == nil` 永远不过）。
- 根因：`RootView.presentBigBang` 里在 `host.present` 之前写 `controller.presentationController?.delegate = controller`，此时 `presentationController` 还是 nil，`presentationControllerDidDismiss` 永远不回调，`@State bangController` 没被清空。
- 解法：在 `BigBangSheetController.viewDidAppear` 里再设 `presentationController?.delegate = self`（present 之后才存在）；复制按钮的主动 dismiss 在 completion 里调 `onDismissed`。教训：presentation 相关的 delegate/property 一律在 `viewDidAppear` 之后碰。

### 41. 顶部安全区位移被补了两次（正文首行顶进状态栏渐隐区）
- 现象：有历史时正文首行比无历史时高 14pt；状态栏安全区从 0 变成 44 时 offset 又偏 44pt。
- 根因一：`bodyTopOffset` 用 `boundingRect.height + textContainerInset.top`，但 `boundingRect` 已不含 inset、前缀首行本身就在 inset 处，重复加了 14pt。改用 `lineFragmentRect(forGlyphAt:)` 的行片段坐标：正文首字行的 `minY` 就是前缀总高；历史首字行的 `minY` 就是留白高度（空行/换行 glyph 没有可视 bounds，`boundingRect` 反而不可靠）。
- 根因二：`SoftEdgeTextView.layoutSubviews` 里 `wasAtTop` 已经把 offset 改成 `-target.top`，`Coordinator.handleTextViewLayout` 又按 `topDelta` 平移一次。去掉 `layoutSubviews` 里的补偿，统一在 `handleTextViewLayout` 里做幂等处理：`y ≈ oldBodyTop` → 回 `restAtBodyTop`；`y ≈ newBodyTop` → 已对齐不动；否则平移 `-topDelta`。
- 另外 `pendingRestAtBodyTop` 只能在 bounds 高度为 0（首次布局前）保持 true，拿到真实高度后立刻清掉，否则键盘弹出等任何 layout 都会把页面拽回正文顶部。

### 42. 吸附不要和 UIScrollView 的惯性抢 `contentOffset`
- 现象/风险：松手时用 `UIView.animate` 改 `contentOffset`，同时 scrollView 还在 decelerate，两者互相写 offset 会抖。
- 解法：在 `scrollViewWillEndDragging(_:withVelocity:targetContentOffset:)` 里直接改 `targetContentOffset.pointee`，让 UIScrollView 自己减速到目标（系统原生手感）；只有 `willDecelerate == false` 时才用 `UIView.animate` 弹簧收尾；`didEndDecelerating` 再校验一次。长文里还要拦 `targetContentOffset`：正文区的惯性落点不得小于 `bodyTopOffset`（否则快速滑到顶会把历史带出来）；历史顶部上方的空白落点收回到 `historyTopOffset`。

### 43. `textView.text = ...` 会把 `contentOffset` 重置到内容顶部
- 现象：历史改到正文上方后，刚进首页 / 刚粘贴完会直接看到历史（正是要求要隐藏的内容）。
- 根因：外部文本变化时 `sync` 里 `textView.text = full` 把 offset 清到 0（内容顶部 = 留白区），之后没有任何人再把它放回 `bodyTopOffset`。
- 解法：替换前先记下是否停在正文顶部（`abs(offset.y - oldBodyTop) < 4`），替换并重算 inset 后调用 `restAtBodyTop`；首次布局把 `pendingRestAtBodyTop` 保持到「目标位置可达（maxY ≥ target）」才清掉，避免布局未稳时被系统夹回。

### 44. 划选时不要把「滚动手势」一起放行；抬手的点击判定要看总位移
- 现象：大爆炸横向划选后往下拖选，词块区同时滚动，很难选竖向的词；松手时还容易误触发 anchor toggle，把已选中的词取消。
- 解法：划选手势 `.began` 时直接 `scrollView.isScrollEnabled = false` 冻结内容，`.changed` 不再要求横向占优（任意方向均可从 anchor 扩选），`.ended/.cancelled/.failed` 恢复滚动且不动 `picked`；只有总位移 < 6pt 才当点按 toggle。

### 45. 用户明确「历史记录一直做不好」→ 取消全部历史 UI，只留首页；历史改为 App 文件夹里的 TXT
- 用户要求：界面只保留首页，取消历史页与各种历史 UI/手势；旧页直接以 TXT 存进 App 文件夹（Documents，文件 App 里可见），最多 10 条，超出自动删。
- 做法：`NoteStore` 删除 `history`、`history.txt`、`Snapshots/`；`replaceCurrent` 时 `archiveHistory` 写 `历史-YYYYMMDD-HHmmss.txt`（同秒重名加序号），`trimHistoryFiles` 按文件名排序只留 10 条。旧 `history.txt` 启动时迁移成历史 TXT 再删除。
- `EditorView` 回归简单版：只有正文，`sync` 仅在有外部文本变化时灌入并重置选区；`textViewDidChange` 只回写 `store.text`，不重套属性（保输入法组合态）。
- 教训：同类需求反复被打回时，优先按用户新方案**整套删干净**，不要在半成品上继续修补。

### 46. 大爆炸「横条丑」→ 用系统官方 grabber + 系统 sheet 材质；划选代码固化
- 系统 `UISheetPresentationController` 自带官方 grabber：`sheet.prefersGrabberVisible = true` 即可（点按切档、拖动跟手）。不要再自绘胶囊，也不要覆写 `preferredCornerRadius`（让系统按 iOS 26 默认外观来）。
- 内容视图不要 `.background(Color(.systemBackground))`：那会把系统 sheet 自己的材质（iOS 26 半透明/玻璃）盖成一块死白，看起来就不像官方弹窗。保持背景透明，露出 sheet 材质。
- 边缘柔化：在 `ChipBoardView.layer` 上加 `CAGradientLayer` mask（clear → black → black → clear，顶部约 14pt、底部约 22pt），与首页 `SoftEdgeTextView` 同一套做法，不用实色遮罩。
- **固化**：大爆炸划选逻辑（`ChipBoardView.handleSelect`、`chipID(at:)`、`gestureRecognizerShouldBegin` / `shouldRecognizeSimultaneouslyWith`、划选开始 `scrollView.isScrollEnabled = false` 冻结滚动、结束恢复）是已跑通的关键代码，**未经用户点名不要再改**；只允许改外观/布局/滚动条/边缘柔化。

### 47. 参考 TxtEdit 系统弹窗截图 → 去掉横条、全屏贴顶、边缘柔化随滚动边界收起
- 截图观察（iOS 26 原生 sheet）：顶部没有 grabber 横条；大圆角、系统材质；半屏时背后内容仍可见、上拉可到顶部全屏；弹窗内的边缘过渡只在内容还能滚的一侧出现，不是固定糊边。
- 做法：
  - `sheet.prefersGrabberVisible = false`，不再显示灰横条（拖动、点按档位、惯性吸附仍由系统 sheet 处理，不丢功能）；
  - `large` 档位直接返回 `context.maximumDetentValue`（不再 `- 44`），全屏时像官方 sheet 一样贴顶、保留系统圆角与安全区；
  - header 顶部留白 18 → 22，匹配无横条时的大圆角呼吸感；
  - `ChipBoardView.updateEdgeFade()` 按 `contentOffset` 与 `maxOffset` 只保留「还有内容可滚」那一侧的渐隐（滚到顶/底或内容不足一屏就收掉），并在 `scrollViewDidScroll` 实时刷新（`CATransaction` 关隐式动画）。
- 固化不变：`handleSelect` / `chipID(at:)` / 手势委托 / 冻结滚动一行未动。
- 教训：系统弹窗的「官方感」来自默认材质、圆角与留白；参考截图先看它**没有**什么（无横条、无实色遮罩、无额外装饰），往往比继续加东西有效。

### 48. v3.1 build 14：弹窗期间锁键盘 + 仅标题栏拖动 + 点外部关闭 + 划选可取消
- 锁键盘：`NoteStore.isKeyboardLocked`（@Published）+ `BigBangSheetController.onKeyboardLock` 在 viewDidAppear/viewWillDisappear/presentationControllerDidDismiss 置值；`EditorView.Coordinator.applyKeyboardLock` 在弹窗期间 `resignFirstResponder` + `isEditable=false` + `isSelectable=false`，关闭恢复；`textViewShouldBeginEditing` 与 `shouldChangeTextIn` 也返回 `!isKeyboardLocked` 兜底。不加这条时点面板外正文会重新第一响应者呼出键盘。
- 点外部关闭 + 不穿透：在 `presentingViewController.view`（root view）上加透明 `shield`（在 presented sheet 之下），tap 关闭弹窗；同时挡住正文触摸。`presentationControllerDidDismiss` 与 `viewWillDisappear` 都要 `removeWindowShield()`。
- 仅标题栏拖动：**不要替换系统 sheet drag pan 的 delegate**（也勿覆盖 `UIScrollView.panGestureRecognizer.delegate` 或造 failure requirement）。做法是 `presentedView` 上自加 `HeaderDragFilter.pan`（`gestureRecognizerShouldBegin` 要求起点在顶部标题栏带 safeArea.top+56 内且纵向为主），松手按位移方向 `sheet.animateChanges { selectedDetentIdentifier = ... }` 在 medium ↔ large 间切换。
- 划选取消：`ChipBoardView.handleSelect` 改回「按下记 anchor + pickedBeforeDrag 基线；`.changed` 用 anchor..当前词的路径集合与 baseline XOR；路径与上次相同（appliedRange）不回写；点按（位移 < 6）toggle 该词」。注意「回划取消」= 指尖缩回后路径变短，XOR 自动撤销之前扩进去的选中；如果手指划回经过已选中的词，则那条路径上的已选词会被取消。之前以为 `didToggleAnchor` 丢失是因为旧逻辑只 `if !picked.contains(id) { onToggle }`，永远不会取消。
- 文档/版本：3.1 build 14（Debug/Release 两处 `CURRENT_PROJECT_VERSION=14`）。

### 49. v3.1 build 15：右下角圆形大爆炸按钮（跟随键盘）+ 去掉复制/保存文件 + 弹窗不随普通拖动下滑 + 点按 toggle
- 去掉的功能：键盘上方三胶囊（`KeyboardBar.swift` 已删）、`EditorView` 的 `inputAccessoryView`/`makeAccessoryBar`、`RootView` 的 `fileExporter`/`ExportDocument`/`fileDialogDefaultDirectory`/`beginExport`/`presentExport`、`FolderSaver.swift`（已删）及 `NoteStore.flush()` 里的 `mirrorIfPossible`。工程是 `PBXFileSystemSynchronizedRootGroup`，直接删文件即自动出列表。
- 圆形悬浮按钮：`RootView` 的 `.overlay(alignment: .bottomTrailing)` 放 54pt 圆形 `Image(systemName: "sparkles")`；iOS 26 用 `.glassEffect(.regular.interactive(), in: .circle)`，低版本 `ultraThinMaterial` 圆底 + 细描边 + 阴影。`openBigBang` 之前先 `guard bangController == nil`。
- 键盘跟随：`KeyboardInsetObserver` 监听 `keyboardWillChangeFrame` / `keyboardWillHide`，用 `keyboardHeight = window.bounds.height - frame.origin.y`（顶边超出窗口即为 0），`inset = max(keyboardHeight - window.safeAreaInsets.bottom, 0)`；按钮 `.padding(.bottom, 18 + inset)`。SwiftUI bottom overlay 本身已在底部安全区上方，所以要减 `safeAreaInsets.bottom`。
- 弹窗不随普通拖动下滑：`BigBangSheetController` 设 `isModalInPresentation = true`，并实现 `presentationControllerDidAttemptToDismiss` 把 `selectedDetentIdentifier` 复位；`ChipBoardView.scrollView.alwaysBounceVertical = true`（原来是 `false`）让滚到顶继续下拉由滚动视图自己回弹。仍不碰系统 sheet drag pan 的 delegate/failure requirement。仅 `HeaderDragFilter`（标题栏带 `topInset + 56` 起手、纵向为主、松手位移 >60pt `animateChanges` 切档）能切换档位。
- 点按 toggle 根因：原逻辑靠划选 `pan` 的 `.ended` 且位移 <6pt 判断点按；但 `UIPanGestureRecognizer` 需要位移才进 `.began/.changed/.ended`，纯点按拿不到 `.ended` → 点已选词取消不了。改法：`scrollView` 上加独立 `UITapGestureRecognizer`（`numberOfTapsRequired=1`、`cancelsTouchesInView=false`、`delegate=self`），`handleTap` 用 `gesture.location(in: contentView)` + `chipID(at:)` 命中后 toggle `picked` 并 `onSetPicked`；`handleSelect` 的 `.ended` 只 `endSelection()` 不再 toggle。
- 划选连续 `.changed`：先本地写 `picked = target` 再 `onSetPicked`，保证 SwiftUI 回灌前下一次 `.changed` 读到最新基线；路径 = `anchor..当前词` 与 `pickedBeforeDrag` 做 XOR（`appliedRange` 去重），回划自动取消。基线语义（已选词划过去会取消、回缩恢复）**未改**，用户要的就是两侧都 toggle。
- 版本：3.1 build 15（两处 `CURRENT_PROJECT_VERSION=15`）。本轮用户未说「推送/编译」，只改代码+文档、未 commit/push/触发构建。

### 50. v3.1 build 16：内容区拖动不再带动弹窗 + 按钮键盘态切「收起键盘」
- 用户复测 build 15 仍出现：大爆炸弹窗里手指按着词块区往下拉，整块面板（白卡）跟着往下滑再弹回。根因：`isModalInPresentation = true` 只禁「关闭」，系统 sheet 自带的阻尼拖动 pan 仍会接管词块区起手的纵向拖动（`isModalInPresentation` 下松手弹回，但过程中面板确实整体下移）。`alwaysBounceVertical = true` 不足以让滚动视图抢到手势。
- 修法：新增 `ContentVerticalDragBlock`（挂在 `ChipBoardView` 上、即词块滚动视图所在视图），是只负责手势仲裁、不做位移的 `UIPanGestureRecognizer`：
  - `gestureRecognizerShouldBegin` 仅在纵向为主（`abs(t.y) >= abs(t.x)`）时启动；
  - `shouldRecognizeSimultaneouslyWith` 只放行词块自己的滚动 pan、横向划选 pan、点按 tap；
  - `shouldBeRequiredToFailBy` 让**不在同一视图上的其它 pan**（系统 sheet 拖动 pan）必须等它失败才能开始 → 拦截器 begun 后系统拖动不启动，面板不动；
  - 不替换系统 sheet drag pan 的 delegate/target/failure requirement（v2.8 闪退教训），只在 `viewDidAppear` 与 `viewDidLayoutSubviews` 幂等挂一次（`contentBlock` 判空）。
- 按钮双态（`RootView`）：`KeyboardInsetObserver` 新增 `@Binding var visible: Bool`（`inset > 1` 即键盘可见，`keyboardWillHide` 置 false）。键盘收起时按钮显示 `sparkles` → 点开大爆炸；键盘升起后 `ZStack` 内两图标交叉淡入缩放旋转（0.22s，减弱动态用 0.15s），变为 `keyboard.chevron.compact.down`（收起键盘向下图标），点击 `store.textView?.resignFirstResponder()` 收键盘；`accessibilityLabel` 随态切换「大爆炸 / 收起键盘」。
- 风险/待真机确认：拦截器是否真能压住系统 sheet 拖动（若 `shouldBeRequiredToFailBy` 对手势关系的规则在 iOS 26 未生效，面板可能仍会跟手滑一下再弹回）；横向划选与点按是否仍正常（已放行白名单）；键盘弹出/收起过程中图标切换与按钮上移的动画是否顺。
- 版本：3.1 build 16（两处 `CURRENT_PROJECT_VERSION=16`）。本轮用户未说「推送/编译/构建」，只改代码+文档。

### 51. v3.1 build 17：按钮高度回正 + 词块改窄扁 + 划选按起手状态添加/取消
- 按钮太高：截图里键盘升起后按钮跑到屏幕上部（约 y=127pt，键盘顶约 485pt）。根因是**双重上移**——SwiftUI 默认键盘安全区已经把底部 overlay 抬到键盘上方，我们又加 `keyboardInset`（键盘插入高度 − 底部安全区），于是抬了两次。修法：删掉 `keyboardInset` 与手算偏移，只保留 `.padding(.bottom, bangButtonMargin)`，位置完全交给 SwiftUI 键盘避让（按钮贴在键盘右上 18pt、右侧 18pt）；`KeyboardInsetObserver` 简化为 `KeyboardVisibilityObserver`（只维护 `visible`，供 `sparkles` / `keyboard.chevron.compact.down` 双态与「点收起键盘」使用）。
- 词块框太大：`chipMinHeight` 44 → 30、左右 padding 10/5 → 7/5、`spacing` 6 → 5、`lineSpacing` 7 → 5、`cornerRadius` 9 → 7，15pt 字下单字词块约 29×30pt（接近窄正方形），上下更扁。
- 划选语义：原 `formSymmetricDifference(path)` 与已有选中互斥翻转，导致先选一段、再划另一段与已选重合时会被取消。改为**按起手词状态分模式**：`.began` 时记 `dragRemoving = picked.contains(anchorID)`；`.changed` 时添加模式（起点未选）`baseline.formUnion(path)`、取消模式（起点已选）`baseline.subtract(path)`；回划路径缩短仍按同模式恢复 baseline。点按 toggle 不变（点已选取消、点未选选中）。
- 版本：3.1 build 17（两处 `CURRENT_PROJECT_VERSION=17`）。本轮用户未说「推送/编译/构建」，只改代码+文档。
- 风险：按钮位置依赖 SwiftUI 键盘安全区避让，若在 iOS 26 上 overlay 不随键盘上移（罕见，例如外层忽略键盘安全区），需改为 `.ignoresSafeArea(.keyboard)` + 手算 inset 的单一来源方案；词块变矮后点击/划选命中区仍够用（30pt 高 + 2pt 容差），但需真机确认手感。

### 52. v3.1 build 18：大爆炸边缘柔和过渡不再依赖「内容填满」才出现
- 用户反馈：大爆炸弹窗文字没填满那半个弹窗时，往上滑就失去边缘模糊过渡；填满窗口时才有。根因：`ChipBoardView.updateEdgeFade()` 在 build 13 后改成「按可滚动性只保留可滚侧」——`maxOffset = contentSize.height - bounds.height`，内容不足一屏时 `scrollable == false`，`topFade`/`bottomFade` 都归 0 → mask 变成全黑（无任何渐隐）；且到顶/到底也会把过渡归零（用户想要的是固定柔和边缘）。
- 修法：改成固定柔和渐隐（同首页 `SoftEdgeTextView` 的 `CAGradientLayer` mask 做法）：`topStop = 14 / height`、`bottomStop = 1 - 22 / height`，不再看 `contentOffset`/`maxOffset`，与内容高度、滚动位置无关。
- 版本：3.1 build 18。本轮用户未说「推送/编译/构建」，只改代码+文档。
- 风险/验证点：短内容时首行/末行也会被淡淡渐隐（与首页一致，可接受）；真机确认没填满时上滑底部过渡仍清晰、填满时上下都过渡。
### 53. v3.1 build 19：顶部标题栏当导航栏独立于文字渐隐 + 拉大切档两侧空隙动画优化 + 整体架构检查
- 问题 1（第一行与边缘过渡重合）：标题栏本来就在 `ChipBoardView` 外，但词块首行排在 y=2，正好压在顶部 14pt 渐隐带里。处理：明确 `header` 为固定导航栏（「大爆炸」「复制」不渐隐），词块滚动区加 `contentInset.top = topFadeHeight(16)`、`bottom = bottomFadeHeight(22)`，渐隐带高度与留白共用常量；`pendingTopSnap` 首次/重建词块后把 offset 对齐 `-contentInset.top`（切档旋转不重置滚动位置）；细滚动条 `offset`/`total` 折算掉 contentInset，避免进度首段偏移。
- 问题 2（往上拉大时左右两侧空隙消失动画突兀）：最大档位原来是 custom `maximumDetentValue`，系统只按高度插值，宽度边距/圆角跳变。改用内置 `.large()`，由系统统一对高度、两侧边距与圆角做连续插值；`sheet.animateChanges` 闭包内补 `self.view.layoutIfNeeded()`，词块宽度随 sheet 外框同事务变化。
- 整体架构检查结论：导航栏拖动 `HeaderDragFilter`（`presentedView`、起点 `topInset + 56` 内）与词块区拦截 `ContentVerticalDragBlock`（挂在 `ChipBoardView`，不含 header）作用域不重叠；划选冻结 `isScrollEnabled = false` 不影响 `contentInset` 与点按 tap；`medium` 仍 custom 0.52、`large` 内置 `.large()`，`ids.first!`/`ids.last!` 与 detents 顺序一致；闭包均 `[weak self]`、filter 代理属性均 weak，无循环引用；无已删导出功能残留。
- 版本：3.1 build 19（两处 `CURRENT_PROJECT_VERSION=19`）。用户已明确授权三点完成后直接推送编译。
- 构建补充（run `51367129282`）：推送与触发一次成功；等待期间遇到一次 GitHub API `HTTP 502`，且重试脚本误用 `status` 作变量名（zsh 中 `status` 是 `$?` 的只读别名）导致重试循环直接退出。教训：**zsh 下后台 watch 脚本状态变量禁用 `status` 命名（改用 `run_state`）**，502 后按 `gh run view` 查到的真实状态继续 watch 即可，不要重推构建。
### 54. v3.1 build 20：按 HIG Sheets / Detents 把切档交还系统原生拖拽（不再手写动画）
- 用户贴来 Apple HIG Sheets/Detents 规范与「优化大爆炸弹出 UI、跟手拖拽、系统级 spring、不要生硬切换」的诉求。核心可落地项：**原生跟手拖拽 + 速度吸附 + 不覆写系统 spring**。
- 根因：build 14 加的 `HeaderDragFilter` 在 `presentedView` 上另挂一个 pan，只在 `.ended` 按 `translation.y > 60` 调一次 `sheet.animateChanges { selectedDetentIdentifier = ... }` —— 无跟手、无速度、无连续圆角/宽度插值，且与系统 sheet 自带 drag pan 在同一视图竞争。build 16 起 `ContentVerticalDragBlock`（挂在 `ChipBoardView`）已压住内容区起手的系统拖动，标题栏起手的系统拖动因此可安全启用。
- 修法：删除 `HeaderDragFilter` / `applyHeaderDrag` / `configureSystemDragPanIfNeeded` / `dragZoneHeight`，标题栏切档完全交还系统 `UISheetPresentationController` 自带 drag pan；不改系统手势的 delegate/target/failure requirement（v2.8 闪退教训）；保留 `isModalInPresentation = true` + `presentationControllerDidAttemptToDismiss` 兜底（下滑不关闭、系统弹簧回弹）。顺手给 `ChipBoardView.layoutSubviews` 加宽度/底部留白守卫并拆出 `layoutChips(width:)`，`rebuildChipViews` 时置 `layoutWidth = -1` 强制重排，避免跟手拖拽期间每帧重排所有词块掉帧。
- **刻意不采纳通用提示词里的三项**（与用户已确认需求冲突，别改回去）：
  - `presentationDragIndicator(.visible)` → 用户参考 TxtEdit/「文件」App 明确不要顶部横条，`prefersGrabberVisible = false`；
  - `interactiveDismissDisabled(false)` / 下滑关闭 → 用户明确「下滑不关闭、点弹窗外部关闭」，保持 `isModalInPresentation = true` + 透明 shield；
  - `presentationDetents([.medium, .large])` 的精确 50% medium → 保持 custom `0.52 * maximumDetentValue` + 内置 `.large()`（半屏略低给原文多留空间，全屏由系统连续插值两侧留白与圆角）。半屏不变暗、全屏变暗（`largestUndimmedDetentIdentifier = medium`）也沿用已确认观感。
- 版本：3.1 build 20（两处 `CURRENT_PROJECT_VERSION=20`）。**本轮用户未说「推送/编译/构建」，只做本地改动+文档，不 push、不触发 Actions。**
- 风险/真机确认点：系统 sheet 自带 drag pan 在标题栏起手能否仅凭 `ContentVerticalDragBlock` 就与内容区拖动正确分工（若内容区仍能带动面板，优先检查拦截器的 `shouldBeRequiredToFailBy` 而非恢复自定义 pan）；半屏继续下拉是否被系统原生弹簧弹回且不关闭。
- 构建补充（run `51518336847`）：用户说「编译」后一次 push（含 `9f466bf` 文档提交）+ 一次 workflow 触发，构建 1m27s 一次成功，无编译错误；产物校验如上。
### 55. v3.1 build 21：词块起手任意方向划选 + 固定词块背景消除切档闪烁
- 问题 1（词块点击后往下滑却拖动了弹窗）：`select` pan 仍限 `abs(t.x) >= abs(t.y)` 才 begin，`ContentVerticalDragBlock` 也只在 `abs(t.y) >= abs(t.x)` 时启动。词块上起手横向/斜向后转纵向时守卫直接失败，外部 pan 的 failure requirement 解除 → 系统 sheet drag pan 抢走手势，进入 detent 拖动而非划选。
- 修法（最小改动，不动系统 pan 的 delegate）：
  - 新增 `ChipBoardView.isOnChip(at pointInBoard:)`：用 `point + scrollView.contentOffset` 还原 `contentView` 坐标，检查 `chipFrames` 2pt 容差；不做 `chipID(at:)` 的 6pt 最近邻扩张，让「明确在空白处起手」更容易触发滚动/切档。
  - `ChipBoardView.gestureRecognizerShouldBegin` 只管 `selectGesture`，用 `origin = location - translation` 还原起手点 → `isOnChip(at: origin)` 即 begin，不限横/纵/斜；起手后 `handleSelect(.began)` 冻结 `scrollView.isScrollEnabled = false`，滚动自然让位，结束恢复。**没有**给 `scrollView.panGestureRecognizer.delegate` 赋值（B12 红线）。
  - `ContentVerticalDragBlock` 保留类与 `shouldBeRequiredToFailBy` 的已验证仲裁方式，但 `gestureRecognizerShouldBegin` 改为「还原起手点 + `board.isOnChip(at:)`」且不限方向；只在词块起手的触摸上压住系统 sheet pan，空白处/标题栏起手立刻失败 → 系统原生跟手与弹簧感完全保留。
- 问题 2（medium↔large 插值时词块背景「灰→白→灰」闪烁）：未选中背景用了动态色 `UIColor.secondarySystemFill`（带透明度且随 trait/elevation 解析），sheet 切档插值改变材质/层级时重新解析导致突变。
- 修法：`ChipBoardView.chipBackground(for:)` 按 `userInterfaceStyle` 返回固定不透明 RGB（浅 `#E9E9EB` / 深 `#38383C`）；选中态改用 `UIColor.tintColor.resolvedColor(with: traitCollection)` 预解析成非动态色；`traitCollectionDidChange` 仅在 `userInterfaceStyle` 或 `accessibilityContrast` 真正变化时 `applyPickedStyles()`；显式设 `contentView.backgroundColor = .clear`（`hosting`/`ChipBoardView`/`scrollView` 原本已 `.clear`）。
- 版本：3.1 build 21（两处 `CURRENT_PROJECT_VERSION=21`）。**本轮用户未说「推送/编译/构建」，只做本地改动+文档，不 push、不触发 Actions。**
- 真机确认点：① 词块起手向下/斜向滑动能否稳定划选且不带动面板；② 空白处起手能否滚动词块/切档；③ medium↔large 全过程中词块背景是否无闪变；④ 深浅外观切换时颜色是否随之更新。
- **后续修正（build 23）**：固定不透明 RGB 在深色外观真机翻车（词块白底、文字不可见），见第 57 条；本条的手势部分保留，颜色部分经 build 23/24 后于 build 25 全面回归系统语义色（第 59 条）。
### 56. v3.1 build 22：App 进后台 / 关闭时大爆炸弹窗自动关闭
- 需求：App 到后台之后或者关闭之后，大爆炸弹窗自动关闭（回前台不要残留）。
- 接线：`RootView` 已监听 `@Environment(\.scenePhase)` 并持有 `@State bangController`。在 `.background` 分支先置 `bangController = nil`（让右下角按钮立即恢复，且避免 dismiss completion 回调误清新的控制器），再调 `controller.dismissForAppBackground()`。
- 控制器新增 `dismissForAppBackground()`：`guard presentingViewController != nil, !isBeingDismissed else { return }`，然后 `dismiss(animated: false) { [weak self] in self?.onDismissed?() }`。无动画避免后台动画事务异常；`viewWillDisappear` 幂等清 shield 与 `onKeyboardLock(false)`；主动 dismiss 不走 `presentationControllerDidDismiss`，因此 `onDismissed` 只调一次。
- 覆盖范围：进后台（含锁屏）、从后台被系统杀掉、上划关闭 App（都会经过 `.background`）；若进程被直接终止，弹窗随进程消失，重启后 `@State` 重新初始化也不会残留。 **后续修正（build 26）**：SwiftUI `scenePhase == .background` 的通知晚于系统拍 App 切换器快照，dismiss 被推迟到回前台才生效，重开 App 时弹窗闪一下；已把主关闭入口移到 `AppDelegate.applicationDidEnterBackground(_:)`，见第 60 条。
- 版本：3.1 build 22（两处 `CURRENT_PROJECT_VERSION=22`）。**本轮用户未说「推送/编译/构建」，只做本地改动+文档，不 push、不触发 Actions。**
- 真机确认点：弹窗打开时切后台 / 锁屏 / 上划关闭 App，再回前台确认弹窗已关、键盘锁已释放、右下角按钮恢复显示。
- 构建补充（run `51520753883`）：用户说「编译」后一次 push（`b40bcd5..7a95bfb`，含 build 21/22 与准则文档）+ 一次 workflow 触发，构建 1m36s 一次成功，无编译错误。
- 官方依据核对（按准则第 4 条）：`UIScene.didEnterBackgroundNotification` / `sceneDidEnterBackground(_:)` 明确要求在返回后拍 App 切换器快照前「清理场景的用户界面」；SwiftUI `ScenePhase` 官方示例即在 `.background` 做资源/界面清理；`UIViewController.dismiss(animated:completion:)` 说明在被呈现控制器上调用会转交呈现控制器处理、completion 在 `viewDidDisappear` 后触发。因此 `.background` + `dismiss(animated: false)` + completion 清理符合 Apple 官方推荐，无需改用 `applicationWillTerminate`。
### 57. v3.1 build 23：恢复文字动态语义色 + 深浅自适应不透明动态背景（修复深色白底）
- 真机反馈（build 22 截图）：深色外观下大爆炸词块变成近白圆角底、文字几乎看不见。根因是 build 21 的 `chipBackground(for: traitCollection.userInterfaceStyle)` + `UIColor.tintColor.resolvedColor(with:)` 在 `ChipBoardView` 拿到的是浅色 trait，把颜色一次性快照成固定不透明 RGB，系统深浅外观后来变化时未正确同步（`traitCollectionDidChange` 条件也没救回来）。
- 用户指示：「文字方面你处理有问题，可以恢复原来的文字处理方式；但需要优化文字背景在半屏或全屏状态下背景闪烁问题。」
- 修法（最小改动，只动 `applyStyle`）：
  - 恢复原文字与选中态处理：`label.textColor = on ? .white : (chip.isPunctuation ? .secondaryLabel : .label)`、`on ? UIColor.tintColor : ...`；删掉 `traitCollectionDidChange`、`chipBackground(for:)`、`resolvedColor` 预解析。
  - 未选中背景改为 `static let chipFill = UIColor { traits in ... }` 动态 provider：**只依赖 `traits.userInterfaceStyle`** 返回不透明 RGB（浅 `#E9E9EB` / 深 `#38383C`）。它是动态色，会随系统深浅外观自动重新解析（不会像 build 21 卡在固定浅色）；同时不依赖 sheet detent 插值时的 `userInterfaceLevel`/材质/变暗等 trait，也不透明，因此 medium ↔ large 过程中不会「灰→白→灰」闪烁。
- 教训：**动态色 provider 在 iOS 26 sheet medium 档仍会翻车（见第 58 条）**，本条的「只依赖 userInterfaceStyle 的动态 provider 即可稳定」结论已被 build 24 真机四图证伪，随后固定 CGColor 与自绘也失败；最终在 build 25 回归系统语义色（第 59 条）。手势部分（build 21）与后台关弹窗（build 22）未动。
- 版本：3.1 build 23（两处 `CURRENT_PROJECT_VERSION=23`）。**本轮用户未说「推送/编译/构建」，只做本地改动+文档，不 push、不触发 Actions。**
- 真机确认点：浅色与深色外观下词块文字/背景对比清晰；medium ↔ large 拖动过程中词块背景无闪变。
- 构建补充（run `51521832760`）：用户说「编译」后一次 push（`7a95bfb..6d9c18b`）+ 一次 workflow 触发，构建 2m31s 一次成功；`gh run watch` 中途遇到一次 API 502，按带重试的 watch 继续等待至成功，未重推或重复触发。

### 58. v3.1 build 24：词块背景改固定 CGColor 写 layer，修复 medium 档黑底黑字 / 白底白字
- 用户四图反馈（build 23）：「我希望在拉动窗口的过程中，它能够保持住现在的状态。文字的那个背景色，它能够保持住现在的状态。」
- 四图实际像素比对（1260×2736，PIL 采样）：
  - 深色 large：sheet `(28,28,30)`、词块 `(56,56,60)` = `chipFill.dark` ✓；浅色 large：sheet `(255,255,255)`、词块 `(233,233,235)` = `chipFill.light` ✓；
  - 浅色 medium：sheet `(252,252,252)`、词块 **`(0,0,0)`**，标题 `.label` 也是 `(0,0,0)` → 黑底黑字；
  - 深色 medium：sheet `(29,29,29)`、词块 **`(244,244,244)`**，标题 `.label` 也是 `(244,244,244)` → 白底白字。
- 根因：**medium 档下 `UILabel.backgroundColor` 的动态色（`UIColor(dynamicProvider:)`）被 UIKit / iOS 26 sheet 材质解析成当前 `.label` 的解析色**，与 `label.textColor` 精确同色，词块文字因此几乎不可见；large 档则不触发该解析路径。这也证伪了第 57 条「只依赖 userInterfaceStyle 的动态 provider 就稳定」的结论。
- 修法（最小改动，只动 `ChipBoardView`）：
  - 删除 `static let chipFill = UIColor { traits in ... }`；`rebuildChipViews` 不再设 `label.backgroundColor`（UILabel 默认 nil），背景只写 `label.layer.backgroundColor` 固定不透明 CGColor：未选中 `chipFillCGColor(for:)` 按深浅外观返回 `#E9E9EB` / `#38383C`，选中 `selectedFillCGColor = #007AFF`（与 AccentColor 一致），标点清色。
  - `resolvedInterfaceStyle` 取 `traitCollection.userInterfaceStyle`，`.unspecified` 时退回 `window?.traitCollection` / `UIScreen.main.traitCollection`。
  - `traitCollectionDidChange` 仅在 `userInterfaceStyle` 变化时 `applyPickedStyles()`；`layoutSubviews` 末调 `syncChipLayerColorsIfNeeded()` 做兜底校准（拖动/布局期间若有外部改写立即补回），且只在 CGColor 不等时赋值，不增加 flicker。
  - 文字与选中态仍保持原系统动态语义色（`.white` / `.secondaryLabel` / `.label`），遵守用户「恢复原来的文字处理方式」。
- 真机结果（build 24，用户「依旧是这样的」+ 截图）：深色 medium 词块仍是 `(244,244,244)`（93,855 像素，与标题 `.label` 完全一致），文字不可见；而 build 24 写入的是固定 CGColor `#38383C` / `#E9E9EB`，两者都不是 `(244,244,244)`。说明 medium 档对 `UILabel` 背景的覆盖连 `layer.backgroundColor` 固定 CGColor 都绕不开。
- 教训（后被 build 25 最终取代）：**别再自定义颜色试图绕开 iOS 26 sheet 的材质/颜色解析**；固定 RGB、动态 provider、固定 CGColor、自绘 `BangChipView` 四代方案均告失败，最终按用户指示全面回归系统语义色（第 59 条）。手势部分不变。
- 版本：3.1 build 24（两处 `CURRENT_PROJECT_VERSION=24`）。**本轮用户未说「推送/编译/构建」，只做本地改动+文档，不 push、不触发 Actions。**
- 真机确认点：深色/浅色下 large 与 medium 词块文字与背景对比一致（深灰底白字 / 浅灰底黑字）；从 medium 拉到 large 再拉回、以及拖动中途，词块背景全程不闪不变；选中态仍为系统蓝；系统深浅外观切换时词块背景随之更新。
- 构建补充（run `51523668290`）：自检 A/B/C 通过后一次 push（`6d9c18b..35b5cc5`，含 build 23 文档提交与 build 24 修复）+ 一次 workflow 触发，构建 1m55s 一次成功（Archive/打包/校验/上传全绿）；产物 `/workspace/落纸-v3.1-build24-unsigned.ipa` 959,043 字节，SHA256 `fa034f7193f723c415d92e194f43fc803352794771de4faf43833d2eab6dbedf`，`unzip -t` 无错，`CFBundleShortVersionString=3.1` / `CFBundleVersion=24` / 显示名「落纸」/ `com.phyasiko.minimaltxt` / arm64 `cffaedfe` / `dict.txt` 1,787,593 字节。
- 本次自检表外踩坑（非构建失败，不重推）：① 后台 `gh run watch` 命令必须自带 PAT（`GH_TOKEN` 只在上一命令子 shell 内存里，不落盘），否则 20 次重试全是 rc=4 要求 `gh auth login`；② `gh run view --json` 没有 `duration` / `headMessage` 字段，查询 JSON 字段写错会让整条命令退出码非 0，误看成失败，先以 `status`/`conclusion` 判真实结果。

### 59. v3.1 build 25：最高决策——大爆炸弹窗一律使用系统自带组件与语义色
- 用户指示（原话）：「我觉得你都用系统自带的会比较好一点，你就把它当作是一个系统的弹窗。」
- 背景：build 21～24 为「medium 档背景色保持恒定」连续试了四代方案——固定 RGB → 只依赖 `userInterfaceStyle` 的动态 provider → 固定 CGColor 写 `layer.backgroundColor` → 自绘 `BangChipView`（不用 `UILabel`），真机仍复现深色半屏白底白字（build 24 截图词块 `(244,244,244)`，与标题 `.label` 同色）。越和系统的 sheet 材质解析对抗，越偏离「系统弹窗」的观感与稳定性。
- 决策（与最高准则「参考苹果官方及苹果官方推荐」一致）：
  - 撤销 build 21 / 23 / 24 的全部自定义颜色代码与未提交的自绘 `BangChipView`，恢复 **build 19 验证过的纯系统语义色实现**：`UILabel` + `label.backgroundColor = on ? UIColor.tintColor : (isPunctuation ? .clear : .secondarySystemFill)`、`label.textColor = on ? .white : (isPunctuation ? .secondaryLabel : .label)`；不写 RGB、不写 CGColor、不做 `traitCollectionDidChange` 颜色刷新、`contentView.backgroundColor` 也不再显式设值。
  - 深浅外观、sheet detent 插值、材质/变暗、圆角、手势物理感全部由系统处理，弹窗当作标准系统 sheet 看待。
  - 保留已确认的非颜色改动：build 20 系统原生切档拖拽、build 21 词块起手任意方向划选、build 22 后台自动关弹窗、build 19 导航栏与词块渐隐分离。
- 教训：**「背景色必须恒定」与「全用系统自带」冲突时，以系统自带为准**（Apple HIG 的系统语义色本就会随材质/层级解析，这是系统弹窗的正常行为，不要为了像素恒定去覆写系统）。以后涉及大爆炸弹窗配色，直接查 build 19 的实现，不要再从 RGB / CGColor / 自绘重新发明。
- 版本：3.1 build 25（两处 `CURRENT_PROJECT_VERSION=25`）。**本轮用户未说「推送/编译/构建」，只做本地改动+文档，不 push、不触发 Actions。**
- 真机确认点：弹窗观感与 build 19 一致；深浅外观下词块文字可读；切档时颜色变化属系统材质行为，不再视作需修复的 bug；手势与后台关闭未回退。

### 60. v3.1 build 26：后台关弹窗改到 `applicationDidEnterBackground`，消除重开闪现
- 用户反馈（build 25）：「回到后台和关闭软件之后弹窗会自动关闭，但看起来是重新打开软件的那一瞬间才关，会有一个闪烁。」
- 根因：build 22 把关闭入口挂在 SwiftUI `.onChange(of: scenePhase)` 的 `.background` 分支，且 `dismissForAppBackground()` 把 `onDismissed` 放在 dismiss 的 completion 里。Apple 官方在 `applicationDidEnterBackground(_:)` 返回**之后**才拍 App 切换器快照，而 SwiftUI `scenePhase` 的通知晚于该时机；后台 UI 事务被冻结，dismiss 与其 completion 都被拖到回前台才执行，于是切换器快照里仍带着弹窗、重开瞬间闪一下才消失。
- 修法（按官方生命周期，最小改动）：
  - `AppDelegate.applicationDidEnterBackground(_:)` 同步调用 `BigBangSheetController.dismissActiveForBackground()`：沿 key window 的 `presentedViewController` 链找到 `BigBangSheetController` 并关闭，赶在拍切换器快照前完成 UI 清理。
  - `dismissForAppBackground()` 改为**先同步触发 `onDismissed?()` 并置 nil**（让 `RootView.@State bangController` 立即清空、按钮不延迟出现），再 `dismiss(animated: false)`；`viewWillDisappear` 仍幂等清 shield 与键盘锁。
  - `RootView` 的 `scenePhase == .background` 保留 `store.flush()` 与幂等兜底，正常路径下已无引用不会重复触发。
- 教训：**需要在进后台时消失的界面，清理入口必须在 `applicationDidEnterBackground(_:)` / `sceneDidEnterBackground(_:)` 返回前执行**，不能只依赖 SwiftUI `scenePhase`；且不要在后台 dismiss 的 completion 里清 SwiftUI 状态，后台 completion 可能延迟到回前台。
- 版本：3.1 build 26（两处 `CURRENT_PROJECT_VERSION=26`）。**本轮用户未说「推送/编译/构建」，只做本地改动+文档，不 push、不触发 Actions。**
- 真机确认点：弹窗打开时切后台 → 切回 App 切换器看快照已无弹窗；上划关闭软件再重开，启动第一帧不再闪现弹窗；弹窗期间切后台回前台后按钮与键盘锁状态正常。
- 构建补充（run `51525950165`）：自检 A/B/C 通过后一次 push（`35b5cc5..fbe68af`，含 build 25 系统语义色回归与 build 26 后台关闭时机修复）+ 一次 workflow 触发，构建 1m40s 一次成功；产物 `/workspace/落纸-v3.1-build26-unsigned.ipa` 958,221 字节，SHA256 `7edae742f419435dce375950f06940df763c4b94bfaa23f20413bc5ea41ac0ec`，`unzip -t` 无错，`CFBundleShortVersionString=3.1` / `CFBundleVersion=26` / 显示名「落纸」/ `com.phyasiko.minimaltxt` / arm64 `cffaedfe` / `dict.txt` 1,787,593 字节。

### 61. v3.1 build 27：静止语义色不动，单独治 medium↔large 过渡瞬闪（方案 A）
- 用户指示：build 26 的纯系统语义色只解决了静止态颜色解析/白块，没处理半屏切全屏那一瞬间的闪烁；闪烁可以单独治，不需要退回 build 21～24 的固定色/强锁深色方案。
- 根因判断：两因素叠加——① `ChipBoardView.layer.mask = edgeFadeLayer` 强制整个滚动区走离屏合成，detent 插值时半透明 `secondarySystemFill` 在离屏通道重新合成会短暂变亮（14:28 第一张 `#5A5A5C` → 稳定后 `#48484A`）；② iOS 26 sheet 材质在 medium ↔ large 间插值。
- 按实际代码校正方案 A：mask 挂在 `ChipBoardView.layer` 而非 `scrollView.layer`；切档完全由系统原生 pan 驱动，没有我们的 `animateChanges` / `UISheetPresentationControllerDelegate` 入口。因此以 `ChipBoardView.layoutSubviews` 的 `bounds.height` 变化统一感知拖动与吸附。
- 修法（只动 `ChipBoardView`）：
  - 新增 `lastDetentHeight` / `isDetentMaskFrozen` / `maskRestoreWorkItem` 与 `updateDetentMaskFreeze()`，在 `layoutSubviews` 里先于 `updateEdgeFade()` 调用。
  - 首次布局只记基线、不摘 mask；高度变化 > 0.5pt 且未在冻结态时，包 `CATransaction.setDisableActions(true)` 置 `layer.mask = nil`；每次高度变化 cancel 并重排 0.18s 恢复任务，保证跟手拖动与系统弹簧收敛期间持续无 mask。
  - 高度停稳 0.18s 后无动画 `updateEdgeFade()` + `layer.mask = edgeFadeLayer` 恢复；滚动词块高度不变，静止态边缘渐隐完全不受影响。
  - `applyStyle` 仍为 `secondarySystemFill` / `.label` / `.secondaryLabel` / `tintColor`，未写任何 RGB/CGColor、未锁深色、未改手势与后台关闭。
- 教训：**切档瞬闪与静止态颜色解析是两个独立问题**；先隔离 `layer.mask` 的离屏合成，不动系统语义色，比继续改色值更符合「当作系统弹窗」。若方案 A 仍闪，下一步才考虑过渡期临时不透明背衬（颜色按当前 trait 实时合成，不写死全局 RGB），不回退 build 21～24。
- 版本：3.1 build 27（两处 `CURRENT_PROJECT_VERSION=27`）。**本轮用户未说「推送/编译/构建」，只做本地改动+文档，不 push、不触发 Actions。**
- 真机确认点：浅色/深色下从 medium 拖到 large 再拖回，词块不再「亮一下」；松手停稳后上下边缘渐隐恢复；词块文字与选中蓝不变；划选与标题栏原生切档手势不变。
- 构建补充：随 build 28 一并推送构建（run `51534183724`，产物校验见第 62 条）；真机重点看切档瞬闪是否消失，若仍闪则按本条后备方案 B（过渡期按当前 trait 实时合成临时不透明背衬）处理，不回退 build 21～24。

### 62. v3.1 build 28：首页占位文案去掉「粘贴进来，或者」
- 用户指示：「去掉首页的粘贴进来，直接写那几个文字。然后就可以编译了。」
- 改动：`RootView.swift` 空态占位 `Text("粘贴进来，或者直接开始写")` → `Text("直接开始写")`，同步上方注释；仅改占位文案，未动剪贴板收录 `captureClipboardIfNeeded()`、`NoteStore` 或大爆炸弹窗。
- 版本：3.1 build 28（两处 `CURRENT_PROJECT_VERSION=28`）。
- 构建补充（run `51534183724`）：自检 A/B/C 通过后一次 push（`fbe68af..2942b33`，含 build 26 文档提交、build 27 切档 mask 冻结与 build 28 占位文案）+ 一次 workflow 触发，构建 1m0s 一次成功（Archive/打包/校验/上传全绿）；产物 `/workspace/落纸-v3.1-build28-unsigned.ipa` 958,937 字节，SHA256 `c2c852f701fbecb6744db0e42d45460bf4ba538b512e92a036a89b256227d052`，`unzip -t` 无错，`CFBundleShortVersionString=3.1` / `CFBundleVersion=28` / 显示名「落纸」/ `com.phyasiko.minimaltxt` / arm64 `cffaedfe` / `dict.txt` 1,787,593 字节。

### 63. v3.1 build 29：录屏逐帧证实方案 A 不足，叠加过渡期不透明背衬（方案 B）
- 用户发来落纸真机录屏（220×480、1.75s、103 帧，半屏拉至全屏），要求直接看闪烁过程。
- 逐帧实际像素（sheet 背景 vs 词块背景）：
  - 帧 1–29（半屏静止）：sheet `(28,28,28)`，词块 `(54,54,54)`；
  - 帧 30–38（起手）：sheet `(28,28,28)`，词块 `(54~55)`；
  - 帧 43（过渡峰值）：sheet `(36~38)`，词块 **`(116,116,116)`**；
  - 帧 44–74（上拉过程）：sheet `(26,25,27)`，词块 **`(87~92, 86~91, 88~93)`**；
  - 帧 75–103（全屏静止）：sheet `(26,25,27)`，词块 `(49,48,50)`。
- 结论：sheet 背景全程稳定（28→26），词块却从 54 亮到 88~116 再落回 49，亮度翻倍；**方案 A（build 28 摘 `layer.mask`）未消除闪烁**，主因是半透明 `secondarySystemFill` 在 iOS 26 sheet detent 材质插值期间被重解析/重新合成。
- 修法（方案 B，最小叠加，静止态语义色不动）：
  - `ChipBoardView` 新增 `chipBackdrops: [Int: UIView]`，与 `UILabel` 一一对应、位于 label 下方，静止态 `isHidden = true`；`layoutChips` 同步 frame。
  - `opaqueChipFill(for:)` 按当前 trait 实时合成：把半透明 `.secondarySystemFill` 叠到不透明 `.tertiarySystemBackground`（后者先与 `.systemBackground` 合成保证 alpha=1），得到与静止态视觉等效的不透明 CGColor；**不写死全局 RGB、不锁深色模式**，选中态取当前 trait 的 `UIColor.tintColor`。
  - `updateDetentMaskFreeze()` 进入切档高度插值时启用背衬并将 `label.backgroundColor` 置 clear，停稳 0.18s 后无动画隐藏背衬、恢复 `applyStyle` 系统语义色与 `edgeFadeLayer`。用独立 `UIView` 承托不透明色，避开 build 24 中 `UILabel`（含 `layer.backgroundColor`）在 medium 档被系统覆盖的坑。
- 教训：**真机录屏逐帧取色比文字推断可靠**；先确认「sheet 背景稳定、只有半透明填充亮起」即可锁定 `secondarySystemFill` 材质插值，不必再改色值或自绘词块。静止态仍交系统、只在过渡期加不透明背衬，是兼顾「当作系统弹窗」与「不闪」的平衡点。
- 版本：3.1 build 29（两处 `CURRENT_PROJECT_VERSION=29`）。**本轮用户未说「推送/编译/构建」，只做本地改动+文档，不 push、不触发 Actions。**
- 真机确认点：medium ↔ large 来回拖动及拖动中途，词块不再亮到 88~116；停稳后回到系统语义色、上下边缘渐隐恢复；文字、选中蓝、划选手势、后台关弹窗均不变。

### 64. v3.1 build 30：撤底部遮罩，仅留顶部渐隐；「复制」改 iOS 26 Liquid Glass 按钮
- 用户指示：「弹窗最下方不要加遮罩，下方没有任何遮挡；上方加遮罩是因为要显示大爆炸和复制这两个文字。同时把复制按钮优化成 iOS 26 的那一种按钮，就单单两个字。」
- 改动（`BigBangSheet.swift`）：
  - `ChipBoardView`：`edgeFadeLayer.colors` 由四段 `[clear, black, black, clear]` 改为两段 `[clear, black]`，`updateEdgeFade()` 只设 `locations = [0, topStop]`；删除 `bottomFadeHeight`，`scrollView.contentInset.bottom` 改为 0。底部不再淡出，词块自然显示到弹窗底边；顶部 `topFadeHeight=16` 保留，词块滚入导航栏时淡出。
  - `BigBangSheetContent.header`：抽出 `copyButton`，iOS 26 下 `Button("复制").buttonStyle(.glass)`（Apple 官方 `GlassButtonStyle`，Liquid Glass 胶囊、纯两字、无图标与自定底色）；工程 `IPHONEOS_DEPLOYMENT_TARGET = 17.0`，用 `#available(iOS 26.0, *)` 包住，低版本退回系统默认按钮。
  - 静止态系统语义色、切档过渡期不透明背衬、手势与后台关闭未动。
- 教训：**遮罩只服务于真实遮挡关系**——顶部因为有独立导航栏才需要词块淡出，底部没有遮挡就不该加渐隐；按钮样式直接用系统 iOS 26 提供的 `buttonStyle(.glass)`，不自绘胶囊/不写死颜色，符合最高准则「参考苹果官方及苹果官方推荐」。
- 版本：3.1 build 30（两处 `CURRENT_PROJECT_VERSION=30`）。**本轮用户未说「推送/编译/构建」，只做本地改动+文档，不 push、不触发 Actions。**
- 真机确认点：词块最后一行到底部清晰不淡出，向上滚动时仍在导航栏下方淡出；「复制」呈 iOS 26 玻璃胶囊两字按钮，未选中词时禁用态正常；切档瞬闪修复仍生效。

### 65. v3.1 build 31：首页所有文字清空，空态改为「要落笔」纯矢量图形
- 用户指示：「把首页的所有所有文字全部去掉。只留下一个像在纸张上要落笔的一个矢量图形。一旦首页有文字，那个矢量图形就消失掉。」
- 改动（`RootView.swift`）：
  - 删除首页唯一文字 `Text("直接开始写")`（build 28 精简后剩下的占位文案），`safeTopPadding` 注释同步改为描述空态矢量标记位置。
  - 新增 `PenTouchPaperMark`：纯 SwiftUI `Path` 矢量（钢笔笔尖轮廓与中缝 + 纸面基线 + 落笔点圆点），`stroke`/`fill` 均取系统语义色 `Color(.tertiaryLabel)`，深浅外观自适应，不写 RGB、不用图片或 SF Symbol；44×44，位置沿用 `EditorStyle.insetLeft` / `EditorStyle.insetTop + safeTopPadding` 与正文首行齐平；`accessibilityHidden(true)`。
  - `if store.text.isEmpty` 条件渲染：一旦首页出现文字立即消失，无延迟淡出、不与首字重叠；右下角悬浮按钮与 Toast 保持原样。
- 教训：空态引导遵循「打开就是一张纸」的产品设定，宁可用极简矢量意象也不放任何文字；图形仍用系统语义色，符合最高准则「参考苹果官方及苹果官方推荐」。
- 版本：3.1 build 31（两处 `CURRENT_PROJECT_VERSION=31`）。**本轮用户未说「推送/编译/构建」，只做本地改动+文档，不 push、不触发 Actions。**
- 真机确认点：首页空态只有落笔矢量图形、无任何文字；输入任意字符后图形立即消失；深浅外观下图形颜色跟随系统；删除全部文字后图形重新出现。

### 66. v3.1 build 32：按 pstack 审视做全量优化（后台落盘、背衬前提加固、死代码、语义色）
- pstack `poteto-mode` 只读审视列出 5 项，本轮处理其中 4 项（手势仲裁已验证，保持不动）：
  1. **后台落盘时机（高风险，修根因）**：build 26 把弹窗 dismiss 移到 `AppDelegate.applicationDidEnterBackground(_:)`，但 `RootView.scenePhase == .background` 的 `store.flush()` 仍晚于系统拍 App 切换器快照，防抖 0.4s 内最后输入有丢失风险。修法：`AppDelegate` 增 `static weak var activeStore: NoteStore?`（`RootView.onAppear` 注册），`applicationDidEnterBackground(_:)` 中 `dismissActiveForBackground()` 后同步 `activeStore?.flush()`；`RootView.scenePhase` 删 `.background` 分支，后台清理全归一个入口。与 build 26 属同一模式（SwiftUI `scenePhase` 晚于 UIKit 后台回调），按 `principle-fix-root-causes` 一次修净。
  2. **切档背衬前提加固（`principle-attack-the-premise`）**：build 29 假设系统只改写 `UILabel.backgroundColor`，但 build 24 已实测 `layer.backgroundColor` 也会被 medium 档覆盖。修法：新增 `clearChipLabelBackgrounds()` 同时清 `label.backgroundColor = .clear` 与 `label.layer.backgroundColor = UIColor.clear.cgColor`，并在 `updateDetentMaskFreeze()` 切档每帧复写，保证独立 `UIView` 背衬不被不透明 label 反盖。**前提仍待真机逐帧验证**——这是可编译版本，不把静态检查当真机证明（`principle-prove-it-works`）。
  3. **删七处死代码**：`BangAction`、`FlowLayout.swift`、`EditorView.onBigBang`、`NoteStore.insertInline` / `syncPasteboardChangeCount` / `scrollBottomToken`、`ChipBoardView.bottomInset`（连带 `insetChanged` / `lastLayoutBottomInset`）；`docs/ARCHITECTURE.md` 同步去掉过时引用。
  4. **视觉规则统一**：`ToastView` 圆点由写死 `Color.green` 改系统语义色 `Color(.systemGreen)`。首页 `SoftEdgeTextView` 上下渐隐保留——顶部有状态栏、底部有 Home Indicator 与悬浮按钮，与弹窗「底部无遮挡」的真实遮挡关系不同，不属同类不一致。
- **手势仲裁不动**：`ContentVerticalDragBlock` + `ChipBoardView` 双重手势是 v2.8 闪退历史区且已真机验证（自检表 C8）。
- 教训：依赖系统快照时机的后台清理只认 UIKit 回调一个入口；过渡期方案的前提要按历史失败记录逐条核，不能只凭「独立视图应该在下面」的直觉。
- 版本：3.1 build 32（两处 `CURRENT_PROJECT_VERSION=32`）。本轮用户明确「全部优化，优化完成之后提交编译」，按规则一次 commit、一次 push、一次 `build.yml`。
- 真机确认点：进后台前 0.4s 内输入不丢；切档中途词块不再亮到 `(116,116,116)`、不出现黑白反色；首页空态落笔矢量、复制按钮、Toast、划选与后台关弹窗均不变。
- 构建结果：run `51541107911`（commit `6068827`），2m4s 一次成功（Checkout/工具链自检/Archive/打包/校验/上传全绿）；产物 `/workspace/落纸-v3.1-build32-unsigned.ipa`，961,485 字节，SHA256 `4b156fffe183f47009c3b5fb1b0912001893798fd4a705db59e2d8fadd9b372b`，`unzip -t` 无错，`CFBundleDisplayName=落纸` / `CFBundleIdentifier=com.phyasiko.minimaltxt` / `CFBundleShortVersionString=3.1` / `CFBundleVersion=32` / `MinimumOSVersion=17.0`，arm64 `cffaedfe`，`dict.txt` 1,787,593 字节。

### 67. v3.1 build 33：空态图标居中改向；词块区铺满 sheet 修正「过渡冻结从未触发」的根因
- 用户三点反馈：① 空态大图标放首页正中间，手往右、指往左；② 弹窗下半部分仍有遮罩，要求彻底去除；③ 录屏中半屏→全屏的闪烁依旧存在，方案无效。
- **根因（`principle-attack-the-premise`）**：build 27/29/32 的过渡期方案都靠 `ChipBoardView.updateDetentMaskFreeze()` 以 `bounds.height` 变化感知切档，但 `BigBangSheetContent.chipBoard` 从未铺满 sheet（缺 `.frame(maxHeight: .infinity)`），SwiftUI 按内容高度布局 → 切档时 `bounds.height` 不变 → 摘 `layer.mask` 与不透明背衬**从未真正触发**。同一处布局缺陷同时解释了「过渡方案无效」与「下半部分出现与词块区割裂的空白/疑似遮罩」；`edgeFadeLayer` 自 build 30 起已只有顶部 `[clear, black]` 两段，底部确无渐隐。
- 改动：
  1. `BigBangSheetContent.chipBoard` 加 `.frame(maxHeight: .infinity)`：词块区铺满标题栏以下整个 sheet，底部零遮罩，且切档时 `bounds.height` 随 sheet 连续变化，过渡冻结与背衬才真正生效；恢复延时 0.18s → 0.35s 覆盖系统弹簧余振。
  2. `RootView` 空态 `PenTouchPaperMark` 从 topLeading 定位改为首页正中 `.overlay`；44×44 → 96×96，路径水平镜像（笔杆尾在右上、笔尖朝左下落笔点，即「手往右、指往左」），线宽 2.6、落笔点 5.7；仍只用系统语义色 `.tertiaryLabel`，有文字即消失。
- 教训：连续几版叠加过渡期方案都不见效时，先验证「触发条件本身是否成立」，而不是继续给同一条未运行的路径加补丁。用户那段录屏属 build 28 时代（build 30 才撤底部遮罩、build 33 才修触发条件），需装 build 33 重测。
- 版本：3.1 build 33（两处 `CURRENT_PROJECT_VERSION=33`）。按用户「优化完成之后提交编译」一次 commit、一次 push、一次 `build.yml`。
- 真机确认点：首页空态大图标居中、笔杆在右笔尖朝左、有文字即消失；弹窗底部无任何渐隐；半屏↔全屏拖动全程词块不再亮到 `(116,116,116)`。
- 构建结果：run `51542859886`（commit `28da2b7`），2m30s 一次成功（Checkout/工具链自检/Archive/打包/校验/上传全绿）；产物 `/workspace/落纸-v3.1-build33-unsigned.ipa`，961,444 字节，SHA256 `0fa74eef297ca3561ca51bc6903bd6996e315165da98e66b279540538185ec5c`，`unzip -t` 无错，`CFBundleDisplayName=落纸` / `CFBundleIdentifier=com.phyasiko.minimaltxt` / `CFBundleShortVersionString=3.1` / `CFBundleVersion=33` / `MinimumOSVersion=17.0`，arm64 `cffaedfe`，`dict.txt` 1,787,593 字节。

## 六、新的提问给轮转后的自己

1. 先读本文件 + `docs/ARCHITECTURE.md` + `git log --oneline -10`。
2. 需求不明确 → 先找原文（对话分享链接可解析 `conversation-data.json`），拿不到就明说只基于摘要推断。
3. 改 SwiftUI/UIKit API 前，先核对官方签名/可用版本。
4. 用户的"三条真实要求"是判断对错的最高标准，别被旧摘要带偏。
5. 出错时：拉日志 → 定位根因 → 修一次 → 重推 → 把教训写回本文件（并更新五点五自检表）。
6. **用户说「推送/编译」之后，先跑一遍五点五 A / B / C 自检表，再 `git push`**；没碰的文件里若有同类写法（例如 `extension SomeView: Delegate`）也顺手扫一遍，确认没有第二个同类错误。

---

## 七、待补充（轮转时如有新增就继续加）

- [ ] 真机确认（build 15）：圆形大爆炸按钮随键盘上移/收起（外接键盘、旋转、键盘带候选条）、点已选词取消/点未选词选中、划选竖向抖动不误点、文档滚到顶继续下拉面板不跟着滑、只有标题栏能切档、点弹窗外关闭、点外部不穿透正文
- [ ] 真机确认：状态栏模糊观感、长按二级菜单、历史页返回手势、rigid 触感强度、大爆炸原生 sheet 的惯性/吸附/变暗
- [ ] 是否做代码显示（等宽/高亮，用户曾问「代码显示有没有处理过」）
- [ ] 动态类型是否要放开（当前固定 17pt，已列为有意取舍）
- [ ] Share Extension / 单测 target（M1）
