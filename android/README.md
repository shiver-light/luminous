# Luminous Android（工程预留）

> 状态：目录与架构预留阶段（尚未初始化 Gradle 工程与完整应用代码）

## 1. 当前环境检查

- `gradle` / `adb` / `sdkmanager`：当前终端 `PATH` 未配置。
- `ANDROID_HOME` / `ANDROID_SDK_ROOT`：未设置（检测到本机存在 `~/Library/Android/sdk` 目录，尚未验证其中平台版本与构建工具完整性）。
- 根据双平台重构要求，本阶段**不**擅自确定正式发布配置（`applicationId`、`minSdk`、`targetSdk`、签名 Keystore），也不初始化空壳 Gradle 工程或引入跨平台引擎。

## 2. 拟定技术栈

| 领域 | Android 技术选型 | 对应 iOS 实现 | 说明 |
| --- | --- | --- | --- |
| 语言与 UI | Kotlin + Jetpack Compose (Material 3 + 自定义主题) | Swift + SwiftUI | 遵循 `shared/design/` 统一品牌 Token，交互遵循 Android 规范 |
| 构建系统 | Gradle Kotlin DSL (`build.gradle.kts`) + Version Catalog | Xcode (`ios/Luminous.xcodeproj`) | 独立构建与发布 |
| 相机采集 | CameraX（优先）+ Camera2 Interop（手动曝光/对焦/WB/RAW 控制） | AVFoundation (`CameraService`) | 必须接入 `ShutterGate` 原子核销后才可触发捕获 |
| 胶片与相纸渲染 | OpenGL ES 3.0 / GLSL Shader + Bitmap / Canvas | Core Image + Metal (`FilmClassics.metal`, `PaperRenderer`) | 读取 `shared/film/` 与 `shared/paper/` 参数，保证视觉一致 |
| 持久化存储 | Room（快门记录、照片元数据、每日命题）+ DataStore（用户偏好） | SwiftData + UserDefaults | 独立数据库实现，字段语义遵循 `shared/schemas/` |
| 文件存储 | `Context.filesDir` 分目录（`originals/`、`thumbnails/`、`exports/`） | `FileManager`（`Originals/`、`Thumbnails/`、`Exports/`） | 原子写入（临时文件 + `renameTo`），永久保留原图 |
| 传感器与瞬间档案 | `SensorManager`（方向/仰角/滚转）、Location、离线天文算法、Weather API | `CoreMotion`、`CoreLocation`、`WeatherKit` | 遵循 `shared/schemas/moment-metadata.schema.json` |
| 本地通知 | `WorkManager` / `AlarmManager` + `NotificationCompat` | `UserNotifications` | 每日命题与显影完成提醒 |
| 并发与状态 | Kotlin Coroutines + `Mutex` / `StateFlow` | Swift Concurrency + `@MainActor` / `ShutterGate` | 快门核销必须严格串行化 |

## 3. 业务模块映射（iOS → Android）

| 业务模块 | iOS 现有位置 (`ios/Luminous/`) | Android 规划包 (`com.luminous...` 待定) | 共享契约 (`shared/`) |
| --- | --- | --- | --- |
| 每日命题 | `Services/PromptService.swift` | `domain/inspiration/` + `data/inspiration/` | `shared/inspiration/prompts.json` |
| 唯一快门状态机 | `Services/ShutterService.swift` | `domain/shutter/ShutterGate.kt` | `shared/schemas/shutter-state.schema.json` + `shared/testdata/shutter-cases.json` |
| 相机系统 | `Features/Camera/` + `Services/CameraService.swift` | `feature/camera/` + `data/camera/` | `docs/CAMERA_SYSTEM.md` |
| 胶片与相纸引擎 | `Services/FilmEngine/` + `Services/FilterService.swift` | `engine/film/` (GLSL + PaperRenderer) | `shared/film/` + `shared/paper/` |
| 照片存储与显影 | `Services/PhotoStorageService.swift` + `Services/ImageProcessingService.swift` | `data/storage/` + `domain/development/` | `shared/schemas/photo.schema.json` |
| 瞬间档案 | `Models/MomentMetadata.swift` + `Services/Archive/` | `domain/archive/` + `data/sensors/` | `shared/schemas/moment-metadata.schema.json` |
| 时光日历与详情 | `Features/Calendar/` + `Features/PhotoDetail/` | `feature/calendar/` + `feature/detail/` | `shared/testdata/calendar-cases.json` |
| 设置与隐私 | `Features/Settings/` | `feature/settings/` | `shared/schemas/user-settings.schema.json` |
| 设计系统 | `DesignSystem/EditorialDesignSystem.swift` | `core/designsystem/` | `shared/design/tokens.json` |

## 4. 公共资源同步方案

Android 工程初始化后，通过以下任一确定性方式从 `shared/` 同步只读资产（不手工复制）：

1. **推荐**：Gradle `preBuild` 依赖 `syncSharedResources` Task，或调用仓库根目录 `python3 scripts/sync_shared.py --platform android` 将 `shared/` 校验后复制到 `android/app/src/main/assets/shared/`（该生成目录加入 `.gitignore`，不直接提交手工修改）。
2. 构建时校验 `shared/manifest.json` 中的版本与 SHA-256 校验和，确保与 iOS 使用完全一致的命题库、胶片参数、相纸模板与设计 Token。

## 5. 待确认事项（初始化工程前）

- [ ] 确认正式 `applicationId`（例如是否与 iOS `none.Luminous` 保持命名关联）。
- [ ] 确认 `minSdk`（建议 API 26+ 或 API 28+ 以保证 Camera2 / OpenGL ES 3.0 体验）与 `targetSdk`。
- [ ] 确认本机 Android SDK、JDK 17+ 与 Gradle Wrapper 版本。
- [ ] 配置 Release 签名策略（本地 Keystore 路径与环境变量，严禁提交密钥）。
