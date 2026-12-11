# Luminous Android 架构映射

本文档说明 Android 端在继承 `docs/PRD.md`、`docs/SHUTTER_STATE_MACHINE.md` 与 `shared/` 契约时的推荐模块划分与技术边界。

## 1. 分层架构

- **UI 层（Jetpack Compose + Material 3）**：仅负责状态渲染与事件转发，禁止直接操作 `CameraDevice`、Room DAO 或文件系统。
- **ViewModel 层（Hilt / 手动 DI + `StateFlow`）**：管理页面状态与用例编排，与 iOS MVVM 对应。
- **领域与服务层**：
  - `ShutterGate`：使用 Kotlin `Mutex` + Room `@Transaction` 串行化核销当日快门，严禁绕过。
  - `PromptService`：读取 `assets/shared/inspiration/prompts.json` 与 `weights.json`，注入 `Clock` 与 `DayKeyProvider`。
  - `CameraService`：封装 CameraX / Camera2 预览、对焦、缩放、闪光灯与捕获。
  - `FilmEngine` & `PaperRenderer`：OpenGL ES 3.0 / GLSL 实现 `shared/film/presets.json` 定义的 10 阶段管线，并与 `shared/paper/templates.json` 保持像素坐标一致。
  - `PhotoStorageService`：基于 `Context.filesDir` 分目录保存原图、缩略图与导出缓存，使用临时文件 + 原子重命名写入。

## 2. 跨平台测试对齐

Android 单元测试应直接加载 `shared/testdata/shutter-cases.json` 与 `shared/testdata/calendar-cases.json` 作为参数化测试输入，确保状态机与日历边界行为与 iOS 完全一致。
