# Luminous Android 迁移分析与模块映射

> 状态：Phase 1 迁移分析（参考基线：`ios/Luminous/`）

## 1. 迁移总览

Luminous Android 端以现有 iOS 原生工程为唯一行为、UI 审美、业务规则与胶片成像参考实现，采用 **Kotlin + Jetpack Compose + Material 3 基础组件 + Gradle Kotlin DSL + CameraX + Room + DataStore + OpenGL ES 3.0** 独立构建。

## 2. 页面与导航结构映射

| 路由 / 页面 | iOS 对应位置 | Android 规划路由 | 说明 |
| --- | --- | --- | --- |
| 灵光首页 (`Home`) | `App/ContentView.swift` (`InspirationScreen`) + `Components/TodayPhotoStage.swift` | `Screen.Home` | 三态展示（未拍摄命题 / 待显影纸张占位 / 已显影今日作品）、自选确认与设置入口 |
| 快门相机 (`Camera`) | `Features/Camera/CameraView.swift` + `CameraOverlayView.swift` + `CameraParameterDial.swift` | `Screen.Camera` | 深色取景器、胶片盒切换、曝光/焦距/白平衡旋钮、水平仪、前置镜像处理 |
| 时光日历 (`Journal`) | `App/ContentView.swift` (`CalendarScreen`) + `Features/Calendar/LibraryViewModel.swift` | `Screen.Journal` | 月历网格、相纸有效成像区域自适应裁切缩略图、待显影占位、月份滑动 |
| 作品详情 (`PhotoDetail`) | `Features/PhotoDetail/PhotoDetailView.swift` + `PhotoFullScreenView.swift` | `Screen.PhotoDetail(dayKey)` | 正面欣赏、全屏缩放、非破坏性画质调整、撤销/重做、删除（不恢复资格）与导出 |
| 瞬间档案 (`MomentArchive`) | `Features/PhotoDetail/MomentArchiveView.swift` + `MomentArchiveVisuals.swift` + `MomentShareRenderer.swift` | `Screen.MomentArchive(dayKey)` | 背面档案（方位罗盘、天气、太阳/光照、月相、姿态、EXIF、位置）、长图/相卡/去 GPS 导出 |
| 设置 (`Settings`) | `Features/Settings/SettingsViews.swift` + `SettingsViewModel.swift` | `Screen.Settings` | 灵感模式（次日生效）、显影模式与时间、默认胶片、瞬间档案隐私开关、导出缓存清理 |

底部悬浮胶囊导航（`FloatingTabBar`）：
- 左：**灵光** (`Home`)
- 中：**快门** (`Camera`，深绿圆形主按钮)
- 右：**时光** (`Journal`)
- 仅在 `Home` 与 `Journal` 显示底部悬浮导航；进入 `Camera`、`PhotoDetail`、`MomentArchive`、`Settings` 时隐藏。

## 3. 核心业务模块映射表

| 模块 | iOS 对应文件 | 当前实现方式 | Android 对应实现方案 | 可共享资源 (`shared/`) | 平台差异 | 迁移难度 | 依赖关系 | 验收标准 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 唯一快门状态机 | `Services/ShutterService.swift` | `@MainActor ShutterGate` + SwiftData `ShutterRecord`（`@Attribute(.unique) dayKey`），`claim(token:)` 在捕获前原子落库，状态枚举 `capturing/processing/pendingReveal/revealed/failedConsumed/deleted` | `ShutterGate` 单例（`Mutex` + Room `@Transaction` 唯一主键 `dayKey`），状态流转严格一致 | `schemas/shutter-state.schema.json`、`testdata/shutter-cases.json` | SwiftData → Room；Actor/MainActor → `Mutex` + Coroutines | 中 | `Clock`、`DayKeyProvider`、`PromptService` | 通过 `shutter-cases.json` 全部 6 组用例（并发 10 次仅 1 次成功、前置失败不消耗、捕获后失败/删除不恢复） |
| 每日命题与灵感系统 | `Services/PromptService.swift` | `InspirationEngine` + SwiftData `DailyPromptRecord` + UserDefaults 模式偏好；14 分类 880 命题，90 天去重，3% 特殊灵光，自选模式次日生效 | `PromptRepository` + Room `DailyPromptEntity` + DataStore 模式偏好，加载 `assets/shared/inspiration/prompts.json` 与 `weights.json` | `inspiration/prompts.json`、`inspiration/weights.json`、`schemas/inspiration.schema.json` | `UserDefaults` → DataStore；SF Symbols 图标映射至 Compose 矢量图标 | 低 | `Clock`、`DayKeyProvider` | 880 命题完整加载，权重/去重/3% 特殊灵光/次日生效行为与 iOS 一致 |
| 相机采集系统 | `Services/CameraService.swift`、`Features/Camera/*` | `AVCaptureSession` 后台串行队列、防阻塞 `preflight()`、前后置切换、捏合/倍率变焦、点击对焦、曝光/WB 调节、`MotionLevelMonitor` | CameraX (`Preview` + `ImageCapture`) + `Camera2Interop`（手动曝光/WB/对焦）+ `SensorManager` 水平仪 | `docs/CAMERA_SYSTEM.md` | Camera2 设备能力差异大（部分中低端机不支持手动色温或某些焦段） | 高 | `ShutterGate`、相机权限 | 权限拒绝不消耗资格；点击快门先核销后捕获；前后置方向与镜像正确 |
| 胶片模拟引擎 | `Services/FilmEngine/FilmEngine.swift`、`FilmProfile.swift`、`Shaders/FilmClassics.metal`、`Effects/MetalFilmProcessors.swift`、`CubeLUTLoader.swift` | Core Image 10 阶段管线 + Metal 自定义内核（多尺度胶片颗粒、显影不均与撕拉边），支持 4 款 Polaroid Classics | OpenGL ES 3.0 / GLSL Shader + 离屏 FBO，按 `presets.json` 管线顺序与 `profiles/*.json` 参数逐阶段等价实现 | `film/presets.json`、`film/profiles/*.json`、`schemas/film-preset.schema.json` | Metal/Core Image → OpenGL ES 3.0 / GLSL；Android 需统一输入 sRGB Bitmap 方向与色彩空间 | 极高 | `PaperRenderer`、`PhotoStorageService` | 同输入样片渲染 PSNR/SSIM 与视觉对比符合 `IMAGING_MIGRATION.md` |
| 相纸渲染引擎 | `Services/FilmEngine/Effects/PaperRenderer.swift`、`FilmProfile.swift` | `UIGraphicsImageRenderer` 绘制底色、`SplitMix64` 颗粒微纹理、边框压痕与斜角高光，再合成影像窗口 | Android `Canvas` / OpenGL ES FBO，使用同款 `SplitMix64` 伪随机种子与 `templates.json` 坐标 | `paper/templates.json`、`schemas/paper-template.schema.json` | CoreGraphics 原点在左下角，Android `Canvas` 原点在左上角（`templates.json` 已统一左上角语义） | 中 | `FilmEngine` | 输出分辨率、成像窗口边距与底色 hex 与 iOS 逐像素对齐 |
| 照片存储与画质调整 | `Services/PhotoStorageService.swift`、`Services/ImageProcessingService.swift`、`Services/FilterService.swift` | `Application Support/LuminousPhotos/` 下 `Originals/`、`Thumbnails/`、`Exports/` 分目录原子写入，SwiftData `Artwork` 存相对路径与调整参数 | `Context.filesDir/luminous_photos/` 分目录 + 临时文件 `renameTo` 原子写入 + Room `ArtworkEntity` | `schemas/photo.schema.json` | `CGImageSource` → `BitmapFactory` / `ExifInterface` | 中 | `FilmEngine`、`ShutterGate` | 永久保留原图、非破坏性参数可撤销重做、删除清理文件但保留 `ShutterRecord` |
| 日历与自适应缩略图 | `Features/Calendar/LibraryViewModel.swift`、`ContentView.swift` (`CalendarScreen`) | 按本地时区 `YYYY-MM-DD` 索引，支持润年/跨年滑动，日历格子根据 `PaperTemplate` 裁切有效成像区域 | `JournalViewModel` + Compose `LazyVerticalGrid` / `HorizontalPager`，依据 `templates.json` 计算成像窗口裁切 | `testdata/calendar-cases.json`、`paper/templates.json` | SwiftUI `TabView` / `ScrollView` → Compose `HorizontalPager` | 低 | `PhotoStorageService`、`PaperTemplate` | 通过 `calendar-cases.json` 全部日期/闰年/裁切边界用例 |
| 瞬间档案与环境元数据 | `Models/MomentMetadata.swift`、`Services/Archive/*`、`Features/PhotoDetail/MomentShareRenderer.swift` | 8 方位与 12 点钟方向、离线太阳/月相算法、EXIF 提取、可选定位与 WeatherKit、去 GPS 导出 | `SensorManager`（加速度+地磁）+ 离线太阳/月相纯 Kotlin 移植 + `ExifInterface` + `FusedLocationProviderClient` + 可选天气源 | `schemas/moment-metadata.schema.json` | WeatherKit 为 Apple 专属；Android 需评估替代数据源或离线 `.unavailable` 降级 | 中 | 位置权限（可选）、`PhotoStorageService` | 离线天文计算与方向分类和 iOS 一致；分享导出剥离 GPS |
| 延迟显影与通知 | `Services/ShutterService.swift`、`App/LuminousApp.swift`、`ContentView.swift` | 记录 `revealAt`（默认当日 20:00，超时拍摄立即/短延迟），`UNUserNotificationCenter` 定时提醒，显影前遮罩 | `WorkManager` / `AlarmManager` + `NotificationCompat`（Android 13+ 需 `POST_NOTIFICATIONS` 运行时权限） | `schemas/user-settings.schema.json` | iOS `UNUserNotificationCenter` → Android `WorkManager` + 通知渠道 | 中 | 通知权限、`ShutterGate` | 显影前不可泄露照片，昨日未显影不阻塞今日拍摄 |
| 设置与权限管理 | `Features/Settings/*` | Data/Privacy 开关、模式切换（自选次日生效）、导出缓存清理、隐私说明 | `SettingsViewModel` + DataStore + Android 运行时权限引导（含“不再询问”跳转系统设置） | `schemas/user-settings.schema.json` | Android 13+ 通知权限、Android 10+ Scoped Storage (`MediaStore`) 导出 | 低 | DataStore、System Settings Intent | 权限拒绝优雅降级，缓存清理不影响原图与快门记录 |
| 设计系统 | `DesignSystem/EditorialDesignSystem.swift`、`Components/FloatingTabBar.swift` | 暖白纸张 `#F8F7F4`、深森绿 `#222C25`、衬线品牌字体、细分割线与悬浮胶囊导航 | Compose `LuminousTheme` (`CompositionLocal` + `MaterialTheme` 底层承载)，直接映射 `shared/design/*.json` | `design/colors.json`、`typography.json`、`spacing.json`、`tokens.json` | Material 3 Ripple/Surface 默认样式需显式覆写，避免冲淡编辑感 | 低 | 无 | 深浅色模式颜色、字体层级、间距与悬浮导航视觉与品牌一致 |

## 4. 尚未完全公共化的资源记录

以下内容目前仍在 iOS 代码或局部资产中，后续阶段按需抽离至 `shared/`：

1. **UI 文案与双语标签**：当前中文主文案与英文 Editorial Eyebrow 内联于 SwiftUI 视图与 `MomentMetadata.swift`，后续可抽离至 `shared/localization/`。
2. **胶片对照测试样片**：`shared/testdata/film-reference/` 尚未放入真实标准输入图与 iOS 黄金输出图，将在 Phase 3/4 胶片引擎迁移前补充。
3. **3D LUT 与纸张纹理贴图**：当前 4 款 Polaroid Classics 均未使用外部 `.cube` 或 PNG 纹理，若后续新增使用 LUT/纹理的胶片，直接放入 `shared/film/luts/` 与 `shared/paper/textures/`。

## 5. 分阶段迁移路线（Phase 2+）

1. **Phase 2（核心状态机与灵感日历）**：Room + DataStore 持久化、`ShutterGate`、`PromptService`、`Home` 三态、`Journal` 月历与 `Settings` 基础页。
2. **Phase 3（相机与存储）**：CameraX/Camera2 取景器、参数调节、水平仪、`PhotoStorageService` 原子存储与延迟显影调度。
3. **Phase 4（胶片与相纸引擎）**：OpenGL ES 3.0 10 阶段管线 + `PaperRenderer` + 跨平台参考图比对验证。
4. **Phase 5（作品详情、瞬间档案与打磨）**：`PhotoDetail`、非破坏性编辑、`MomentArchive` 传感器/天文/EXIF/导出、无障碍与真机兼容性回归。
