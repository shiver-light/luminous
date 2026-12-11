# Luminous Android 开发规范

本规范适用于 `android/` 目录下的 Android 原生工程，补充根目录 `AGENTS.md` 的跨平台约束。

## 1. 技术基线（规划）

- 语言与 UI：Kotlin + Jetpack Compose（Material 3 + 自定义主题）
- 构建系统：Gradle Kotlin DSL（`build.gradle.kts`）
- 相机：CameraX + Camera2 Interop
- 图像处理：OpenGL ES 3.0 / GLSL Shader（与 iOS `FilmEngine` 保持视觉一致）
- 传感器：SensorManager
- 数据持久化：Room（元数据与快门记录）+ DataStore（用户偏好）+ `Context.filesDir`（照片文件）
- 本地通知：WorkManager / NotificationCompat

当前处于目录与架构预留阶段，**尚未确定正式 `applicationId`、`minSdk`、`targetSdk` 与签名配置时，不得擅自填入正式发布参数**。

## 2. 架构边界与唯一快门约束

- Composable 函数仅负责 UI 渲染与事件回调，不得直接访问 `CameraDevice`、Room DAO 或文件系统。
- ViewModel 管理 `StateFlow` 状态与用例编排；耗时与硬件操作下沉至 Service / Repository。
- **最重要约束**：任何触发相机捕获的调用必须先通过 `ShutterGate`（`Mutex` + Room 事务）原子性核销当日资格，严禁绕过。
- 日期逻辑必须注入 `Clock` 与 `DayKeyProvider`，禁止散布 `LocalDate.now()` / `System.currentTimeMillis()`。

## 3. 数据、文件与并发规范

- Room 仅保存元数据与相对路径，不保存大图二进制；原图、缩略图、导出缓存分目录存储并永久保留原图。
- 文件写入使用临时文件 + 原子重命名（`renameTo` / `Files.move`）。
- 删除作品后保留当日 `ShutterRecord`；Room Schema 变更必须提供 Migration。
- 相机、图像处理与磁盘 I/O 必须在受控 Coroutine Dispatcher（`Dispatchers.Default` / `Dispatchers.IO`）执行，不得阻塞主线程。

## 4. UI 与无障碍规范

- 遵循 `shared/design/` 的色彩、字体与间距 Token，同时尊重 Android 导航与系统返回交互习惯。
- 关键操作必须提供 `contentDescription`（TalkBack）、字体缩放适配与减弱动画支持。

## 5. 构建、同步与测试规范

- 公共资源必须通过 Gradle Task 或 `python3 scripts/sync_shared.py --platform android` 从 `shared/` 同步至生成目录，禁止手工修改生成文件。
- 单元测试需覆盖 `shared/testdata/shutter-cases.json` 与 `shared/testdata/calendar-cases.json` 中的跨平台测试向量。
- 初始化 Gradle 工程后，标准验证命令应包含：

```bash
./gradlew testDebugUnitTest
./gradlew assembleDebug
```
