# 落纸（极简 TXT）

打开就是一张纸。没有按钮，没有导航栏，没有设置，没有版本号。

- 进入前台自动收录剪贴板：**整页替换**为剪贴板原文，不追加、不加时间戳、不加任何装饰
- 只保留**一条历史**：上一次的内容；在正文顶部使劲下拉拉出历史页（带阻力、震动与 Q 弹回弹），到顶后下拉返回，长文滚动不误触
- 正文铺满整屏（含状态栏与底部横条区域），以渐隐蒙版让文字在上下边缘柔和淡出，不被安全区硬切半行
- 停止输入 0.4s 自动保存，切后台立即落盘，原子写 + 20 份快照
- 页面任意位置长按都能呼出菜单：一级为拷贝 / 剪切 / 粘贴 / 全选，展开后只有 **大爆炸**（分词选词）与 **存到文件夹**；系统简⇄繁、自动填充、查询、翻译、搜索网页、学习、共享全部移除
- 「存到文件夹」调用系统 `fileExporter` 存成 .txt，可选任意文件夹（含 iCloud 云盘）；不再用文件夹书签静默写入
- 深色模式跟随系统；App 图标有明暗两套
- 支持「打开方式 / 文件 App」直接打开 `.txt`（`LSHandlerRank = Owner`）

## 状态

v2.4（build 6）：状态栏/底部横条改为「渐隐蒙版」确定性淡出（不再依赖 iOS 26 无栏失效的 ScrollEdgeEffect）；长按拖动选字修复手势并发；大爆炸覆盖层铺满整屏并补出现动画。

v2.3（build 5）：正文铺满整屏并用渐隐蒙版做上下边缘柔和过渡（不再被状态栏/底部横条硬切半行）；长按选中词并可继续滑动扩选；大爆炸改为自定义底部面板，仅顶部横条可拖动，滚动条改为自绘细条；版本 2.3 build 5。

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
