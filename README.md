# 落纸（极简 TXT）

打开就是一张纸。没有按钮，没有导航栏，没有设置，没有版本号。

- 进入前台自动收录剪贴板：**整页替换**为剪贴板原文，不追加、不加时间戳、不加任何装饰
- 只保留**一条历史**：上一次的内容；在正文顶部使劲下拉拉出历史页（带阻力、震动与 Q 弹回弹），到顶后下拉返回，长文滚动不误触
- 状态栏区域不与文字重叠：iOS 26 起用系统滚动边缘效果 `UIScrollEdgeEffect(.soft)`，文字从状态栏下方自然淡出；旧系统用底部渐隐的同色遮罩
- 停止输入 0.4s 自动保存，切后台立即落盘，原子写 + 20 份快照
- 页面任意位置长按都能呼出菜单：一级为拷贝 / 剪切 / 粘贴 / 全选，展开后只有 **大爆炸**（分词选词）与 **存到文件夹**；系统简⇄繁、自动填充、查询、翻译、搜索网页、学习、共享全部移除
- 「存到文件夹」调用系统 `fileExporter` 存成 .txt，可选任意文件夹（含 iCloud 云盘）；不再用文件夹书签静默写入
- 深色模式跟随系统；App 图标有明暗两套
- 支持「打开方式 / 文件 App」直接打开 `.txt`（`LSHandlerRank = Owner`）

## 状态

v2.2（build 4）：按 Apple 规范修正状态栏边缘、长按菜单展开箭头、历史页返回手势与转场动画，长按无需选字即出「大爆炸 / 存到文件夹」，导出改用系统文件接口修复闪退；仅手动触发工作流构建。

## 目录

```
MinimalTXT/
  App/          入口、根视图、历史页、AppDelegate、从文件打开
  Core/         文稿与落盘（NoteStore）、文件夹授权（FolderSaver）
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
