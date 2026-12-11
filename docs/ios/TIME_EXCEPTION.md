# THE EXCEPTION · iOS Cinematic Interlude

## 入口与业务边界

仅 Debug 构建：原有五个历史日期连续点选 10 次。原点击计数与重置语义、机械音效、7–9 次日期晃动、7–10 次触觉反馈均保留。两个符号操作仍分别进入原有「重新曝光」与「重选主题」二次确认；英文取消语只关闭弹窗。Gallery 不调用业务重置服务。

## 正式弹窗

`TimeExceptionLetter` 是正式触发和 Debug Gallery 共同使用的组件。弹窗挂在 `ContentView` 根视图，遮罩覆盖整个 App 和悬浮 Tab Bar；在安全区域中心自适应布局，宽度不超过 340pt，小屏及 Dynamic Type 下可滚动。

元素依次为 11pt、2.5pt 字距的 `THE EXCEPTION`，26pt 细线沙漏，居中衬线独白，电影出处或 42×30pt 固定矢量 L 签名，两个间距 72pt 的 48×48pt 触控区，最后是独立英文取消语。无可见中文标题、分割线、图标背景及文字操作说明。中文名称只在无障碍与内部语义中保留。

沙漏、手写 L、逆转时钟及四角星芒均为 SwiftUI `Shape`。沙漏入场翻转一次，独白与落款依次淡入；逆转时钟和星芒按键分别播放约 320ms 的非循环动画，然后进入原有确认流程。Reduce Motion 禁用旋转和缩放，仅保留淡入。色彩按 Editorial、Botanical、Darkroom 的局部 `TimeExceptionPalette` 映射，不修改全局 Design System。

## 独白与取消语

`TimeExceptionMonologue.all` 保存用户给定的 12 条原文、出处、语言、字号层级及独立的推荐换行文本；`TimeExceptionDismissal.all` 保存 6 条原文。`text` 不包含视觉换行，避免改写原始内容。原创四句统一使用矢量 L 签名，电影出处为低强调度文本。电影台词及出处在公开发布前仍须核实来源与使用授权。

`TimeExceptionContentStore` 在第 10 次有效点击时分别从两个独立的 `TimeExceptionShuffleBag` 抽取一项，并将两项固定在本次弹窗状态。每个 Bag 保存版本、资源 ID 集合、剩余 ID 和上一条 ID；轮内无重复，换轮时首条不与上一轮末条相同。资源变化时移除失效 ID、保留仍有效的未展示 ID、加入新增 ID；存储损坏时安全重建。状态只保存在本地 `UserDefaults`，不涉及照片、快门或命题存储。

## Debug Gallery

模拟器启动参数：`-timeExceptionGallery`。Gallery 提供双列 12 条独白与 6 条取消语、三种外观、上一条／下一条、随机取消语预览，以及第 7–10 次日期晃动、沙漏、逆转时钟、星芒和退出动效预览。`-timeExceptionGalleryOpen` 可直接展示正式组件；`-timeExceptionGalleryQuote 0...11`、`-timeExceptionGalleryDismissal 0...5` 与 `-timeExceptionGalleryAppearance editorial|botanical|darkroom` 指定初始预览。Gallery 的操作回调不会修改真实照片、快门或灵感，也不会消耗正式 Shuffle Bag。Release 构建无入口。

## 验证状态

本次修改中途的 Debug 模拟器构建通过，并在 iPhone 15 模拟器直接启动 Gallery 检查了暗房样式。用户随后要求停止测试并直接提交，因此最终图形微调、更新后的测试文件、216 组合渲染和真机体验尚未重新执行。旧版彩蛋截图不代表本设计，不能作为本次验收图。
