# MinimalTXT（极简 TXT）

打开就是一张纸。没有按钮，没有导航栏，没有设置，没有版本号。

- 进入前台自动收录剪贴板，落到正文末尾，时间戳分隔；往上滑就是历史
- 停止输入 0.4s 自动保存，切后台立即落盘，原子写 + 20 份快照
- 长按系统菜单里挂两个入口：**大爆炸**（分词选词）与 **存到文件夹**
- 「存到文件夹」只选一次目录，之后点一下直接写入，不再弹选择器
- 深色模式跟随系统；App 图标有明暗两套
- 支持「打开方式 / 文件 App」直接打开 `.txt`（`LSHandlerRank = Owner`）

## 状态

M0 代码已推送，尚未经 CI 编译（按约定：只在明确指令时才触发构建）。

## 目录

```
MinimalTXT/
  App/          入口、根视图、AppDelegate、从文件打开
  Core/         文稿与落盘（NoteStore）、文件夹授权（FolderSaver）
  Editor/       UITextView 封装与系统编辑菜单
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
