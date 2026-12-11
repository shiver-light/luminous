# Luminous Android UI 设计系统与适配规范

## 1. 跨平台 Design System

Android 端通过 `app.luminous.designsystem` 复刻 iOS 极简摄影杂志（Editorial Minimalism）视觉语言：

- **配色（`LuminousTheme.kt`）**：禁用 Material Dynamic Color 覆写；浅色采用暖白纸张 `#F8F7F4`、深森绿 `#222C25`、墨绿正文 `#222822`、灰绿次级 `#858E80`、细分割线 `#DADDD4`、香槟金 `#B49A73`；深色采用 `#151A17` / `#DDE5D9`；摄影页独立采用 `#0C0D0C` / `#F4F3ED` / `#E3C28C`。
- **字体层级（`LuminousTypography`）**：英文品牌 `Luminous.` 与中文命题、页面标题、档案数字使用 Serif；常规功能文字与说明使用 SansSerif；栏目标签采用 11sp 大写字母 + `1.2sp` 字距；十六进制色值与时间/参数采用 Monospace。
- **公共组件（`LuminousComponents.kt`）**：`LuminousTopBar`、`LuminousSectionHeader`、`LuminousDivider`、`LuminousButton`、`LuminousTextButton`、`LuminousSettingsRow`、`LuminousSelectionRow`、`LuminousSwitch`、`LuminousDialog`、`LuminousConfirmationDialog`、`LuminousEmptyState` 与 `FloatingTabBar`。

## 2. 系统栏与 Edge-to-Edge 适配

- `MainActivity` 启用透明系统栏 `enableEdgeToEdge`，`LuminousNavHost` 统一使用 `WindowInsets.safeDrawing`（底部悬浮胶囊不再重复叠加 `navigationBarsPadding`）。
- 切换至 `Camera` 路由时，通过 `WindowCompat.getInsetsController` 自动将状态栏/导航栏切换为浅色图标以匹配 `#0C0D0C` 深色背景；离开摄影页时恢复浅色页面深色图标，避免闪烁与遮挡。

## 3. 图像方向与相纸缩略图规则

- `ImageOrientationHelper.decodeOrientedBitmap` 统一读取 JPEG `ExifInterface.TAG_ORIENTATION` 并仅执行一次旋转/镜像校正；`PhotoStorageService` 生成缩略图与 `FilmEngine` 渲染均走此路径，确保首页、日历、详情页、瞬间档案与导出图方向一致，兼容历史照片且无重复旋转。
- 日历格采用固定比例缩略图容器 + `ContentScale.Fit` 完整呈现含相纸作品，不强制裁剪、不拉伸、不重复添加边框。

## 4. 平台差异说明

- 保留 Android 原生系统返回手势、`android.app.TimePickerDialog`、Scoped Storage / `FileProvider` 分享与 CameraX / Camera2 硬件能力降级逻辑，不强行模拟 iOS 系统控件。
