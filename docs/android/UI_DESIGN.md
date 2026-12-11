# Luminous Android UI 设计系统与适配规范

## 1. 跨平台 Design System

Android 端通过 `app.luminous.designsystem` 复刻 iOS 极简摄影杂志（Editorial Minimalism）视觉语言：

- **配色（`LuminousTheme.kt` & `LuminousAppearance.kt`）**：禁用 Material Dynamic Color 覆写，基于 `shared/design/themes/*.json` 提供三套可切换外观：
  - `editorial`（经典杂志，默认）：暖白纸张 `#F8F7F4`、深森绿 `#222C25`、灰绿次级 `#858E80`、细分割线 `#DADDD4`、香槟金 `#B49A73`、摄影页 `#0C0D0C`。
  - `botanical`（苔绿）：`#E9EDE5` 背景、`#F5F6F0` 卡片、`#CFD9CA` 次级模块、`#344B41` 主色、`#263B30` / `#526653` / `#647567` 文字层级、`#718A70` 强调色、`#CBD3C8` 分割线、`#18231D` 摄影页，搭配轻量 Bento 布局（`LuminousLayoutVariant.BENTO`）与柔和胶囊底栏（`SOFT_CAPSULE`）。
  - `darkroom`（暗房）：`#151716` 炭黑背景、`#1E211F` 表面、`#272D28` 次级表面、香槟金 `#B49A73` 主色与强调色、`#EEEDE5` / `#9DA39A` / `#777F76` 文字层级、`#343934` 分割线、`#0E100F` 摄影页，搭配展厅式排版（`LuminousLayoutVariant.DARKROOM`）与深色极简底栏（`MINIMAL_DARK`）。
- **外观持久化与即时切换**：通过 `UserPreferencesRepository`（DataStore `"appearance_id"`）保存，未知 ID 自动回退至 `editorial`；`AppearanceScreen` 提供固定示例数据的首页/日历/档案实时预览，切换立即生效，不影响每日快门、灵感模式次日生效规则及胶片成像。
- **字体层级（`LuminousTypography`）**：英文品牌 `Luminous.` 与中文命题、页面标题、档案数字使用 Serif；常规功能文字与说明使用 SansSerif；栏目标签采用 11sp 大写字母 + `1.2sp` 字距；十六进制色值与时间/参数采用 Monospace。
- **公共组件（`LuminousComponents.kt`）**：`LuminousTopBar`、`LuminousSectionHeader`、`LuminousDivider`、`LuminousButton`、`LuminousTextButton`、`LuminousSettingsRow`、`LuminousSelectionRow`、`LuminousSwitch`、`LuminousDialog`、`LuminousConfirmationDialog`、`LuminousEmptyState` 与 `FloatingTabBar`。

## 2. 系统栏与 Edge-to-Edge 适配

- `MainActivity` 启用透明系统栏 `enableEdgeToEdge`，`LuminousNavHost` 统一使用 `WindowInsets.safeDrawing`（底部悬浮胶囊不再重复叠加 `navigationBarsPadding`）。
- 切换至 `Camera` 路由或 `darkroom` 外观时，通过 `WindowCompat.getInsetsController` 自动将状态栏/导航栏切换为浅色图标以匹配深色背景；在 `editorial` 与 `botanical` 普通页面恢复深色系统栏图标，避免闪烁与遮挡。

## 3. 图像方向与相纸缩略图规则

- `ImageOrientationHelper.decodeOrientedBitmap` 统一读取 JPEG `ExifInterface.TAG_ORIENTATION` 并仅执行一次旋转/镜像校正；`PhotoStorageService` 生成缩略图与 `FilmEngine` 渲染均走此路径，确保首页、日历、详情页、瞬间档案与导出图方向一致，兼容历史照片且无重复旋转。
- 日历格采用固定比例缩略图容器 + `ContentScale.Fit` 完整呈现含相纸作品，不强制裁剪、不拉伸、不重复添加边框。

## 4. 平台差异说明

- 保留 Android 原生系统返回手势、`android.app.TimePickerDialog`、Scoped Storage / `FileProvider` 分享与 CameraX / Camera2 硬件能力降级逻辑，不强行模拟 iOS 系统控件。
