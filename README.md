# 落纸（极简 TXT）

打开就是一张纸。没有按钮，没有导航栏，没有设置，没有版本号。

- 进入前台自动收录剪贴板：**整页替换**为剪贴板原文，不追加、不加时间戳、不加任何装饰
- 只保留**一条历史**：上一次的内容；在正文顶部使劲下拉拉出历史页（带阻力、震动与 Q 弹回弹），上滑返回
- 停止输入 0.4s 自动保存，切后台立即落盘，原子写 + 20 份快照
- 长按菜单只留基础编辑与 **大爆炸**（分词选词）、**存到文件夹**；系统简⇄繁、自动填充、查询、翻译、搜索网页、学习、共享全部移除
- 「存到文件夹」只选一次目录，之后点一下直接写入，不再弹选择器
- 深色模式跟随系统；App 图标有明暗两套
- 支持「打开方式 / 文件 App」直接打开 `.txt`（`LSHandlerRank = Owner`）

## 状态

v2.0（build 2）：整页替换 + 一条历史 + 菜单清理 + 阻力/震动/Q 弹 + 减弱动态效果适配；仅手动触发工作流构建。

## 目录

```
MinimalTXT/
  App/          入口、根视图、历史页、AppDelegate、从文件打开
  Core/         文稿与落盘（NoteStore）、文件夹授权（FolderSaver）
  Editor/       UITextView 封装与编辑菜单白名单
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
