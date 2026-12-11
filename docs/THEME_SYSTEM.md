# 多维灵感系统

## 内容与兼容

内置 14 种主题，实际数量依次为 poetry 200、character 50、color 80、colorPair 40、geometry 30、light 30、emotion 50、texture 40、symbol 20、perspective 30、constraint 50、narrative 100、contrast 60、object 100，共 880 条，标题全库互不重复。内容清单以 `scripts/build_themes.py` 为生成源；运行该脚本会重写 `Resources/Themes/` 的分类 JSON、6 条特别主题的 `special.json` 及 App 打包的 `prompts.json`。每条主题保存稳定 ID、类型、分类组、标题、引导、结构化视觉参数、特别标记和内容版本；颜色参数另存色名与 HEX 数组。运行时资源加载校验 ID 唯一、色值与非空文字，资源完整性测试检查 14 类数量与必需视觉字段；坏资源回退到内置安全诗意命题。旧 `DailyPrompt` 的 ID、标题和引导保留，类型缺失时按 poetry 显示，照片与快门记录无需改动。

## 抽取规则

分类组权重依次为诗意 25%、颜色 15%、情绪 10%、几何 10%、光影 10%、限制 10%、质感 5%、符号 5%、故事 5%、其他 5%。组内按资源数量抽取并确保每类有机会出现。特别灵光独立以 3% 概率替代普通主题；自选三项最多一项特别主题。优先排除最近 90 天相同 ID、避免与昨日同类；自选优先选三个不同类型和视觉形式。资源不足时逐层放宽过滤，只进行有限次集合抽样，不循环重试。已生成的每日主题及三个候选在 SwiftData 保存完整快照，换页、重启和资源版本变化均不重新抽取。

## 视觉

页面延续暖白背景、墨绿主色和 24pt 边距。Full 显示分类、专属视觉、标题及引导；Compact 在 72–88pt 预览区之外保留分类和标题；Detail 在历史作品下方保留较小视觉标识。颜色主题使用真实纯色色块、双色左右拼接并展示色名与 HEX；几何用 SwiftUI Path/Shape 绘制，物件优先使用本地 SF Symbols 线稿，对 iOS 17 缺少图标的围巾、贝壳、羽毛、桥和扫帚使用自绘 Path；单字与数字采用自适应大字号衬线体；光影、情绪与质感使用静态抽象形状；对立关系左右分栏；诗意与故事使用无边框编辑式排版。所有类型均提供文字替代说明。已显影照片优先，待显影不显示照片。

## 验证

校验 14 类数量、ID 与标题唯一、颜色格式、资源可解析、权重和特别概率配置。以可注入随机源测试去重、候选多样性及资源不足回退。14 类截图位于 `docs/screenshots/themes/`；`actual-home.png` 与 `actual-choice-home.png` 是实际模拟器首页，`special.png` 与分类截图由 Debug 主题预览入口呈现同一套真实主题组件。iPhone SE 辅助字号布局见 `choice-se-accessibility.png`。真机拍摄仍沿用现有 `ShutterGate` 原子核销；主题视图不调用相机或存储服务。真机实拍与显影截图需要用户授权消耗一次当日快门，或改用专用测试设备。

## 多主题视觉系统 V1（Appearance）

除上述每日摄影灵感内容外，应用支持三套跨平台视觉外观（SSOT 定义位于 `shared/design/themes/`）：

- **`editorial`（经典杂志，默认）**：沿用暖白纸张 `#F8F7F4`、深森绿 `#222C25` 与无边框编辑式排版。
- **`botanical`（苔绿）**：自然浅绿 `#E9EDE5` / `#F5F6F0` / `#CFD9CA` 配色与轻量 Bento 圆角模块布局，相机页采用深墨绿控制底色 `#18231D`。
- **`darkroom`（暗房）**：炭黑 `#151716` / `#1E211F` 背景搭配低饱和香槟金 `#B49A73` 强调色与摄影展厅式排版，相机页采用 `#0E100F` 控制底色。

用户可在 **设置 → 外观与布局（`00 / APPEARANCE`）** 实时预览首页、日历与档案示例并即时切换生效（iOS 通过 `UserDefaults` `"appAppearance"` 持久化，Android 通过 DataStore `"appearance_id"` 持久化；未知 ID 自动回退为 `editorial`）。主题切换不修改快门资格、灵感抽取、延迟显影、胶片/相纸渲染参数或历史作品记录。

## Android 14 类灵感视觉对齐

Android 端通过 `InspirationThemeRenderer(theme, mode: ThemeRenderMode)` 与 `InspirationVectorCatalog` 完整对齐 iOS 14 类（880 条常规 + 6 条特别灵光）的视觉表达：

- **三种渲染规格**：`FULL`（4:3 视觉区 + 14dp 圆角 + 引导文案，诗意与故事省略视觉容器）、`COMPACT`（80×80dp 简化视觉 + 10dp 圆角，用于自选灵感候选列表）、`DETAIL`（64×64dp 缩略视觉 + 8dp 圆角，用于作品详情辅助展示）。
- **全量视觉映射**：覆盖 27 种 `geometry` 路径、8 种 `light` 渐变与光晕、5 种 `emotion` 色彩与圆点、5 种确定性 `texture` 纹理、6 种 `perspective` 取景方向、3 种 `constraint` 陶土红斜杠、59+1 条 `contrast` 对照与 50 种 `object` 单色线稿。
- **Debug Gallery**：`src/debug/.../DebugThemeGalleryActivity` 支持 14 类 + 特别灵光、Full/Compact/Detail 与三套外观主题切换，不触碰正式随机池或业务数据。
