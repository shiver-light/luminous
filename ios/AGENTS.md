# Luminous iOS 开发规范

本规范适用于 `ios/` 目录下的 iOS 原生工程（`ios/Luminous.xcodeproj`），补充根目录 `AGENTS.md` 的跨平台约束。

## 1. 技术基线

- 平台与最低版本：iOS 17.0+
- 语言与 UI：Swift / SwiftUI
- 相机：AVFoundation（`CameraService`）
- 图像处理：Core Image + Metal（`FilmEngine`、`PaperRenderer`）
- 数据持久化：SwiftData + FileManager
- 本地通知：UserNotifications
- 测试：XCTest / Swift Testing（`LuminousTests`）与 XCUITest（`LuminousUITests`）
- 架构：Feature-first、MVVM、Service/Repository 分层

优先使用 Apple 原生框架。引入第三方依赖前必须说明必要性、许可证和替代方案。

## 2. 架构边界与唯一快门约束

- SwiftUI View 只负责展示和转发用户操作，不得直接访问 `AVCaptureSession`、SwiftData `ModelContext` 或文件系统。
- ViewModel 负责页面状态和用例编排，不直接实现底层相机或存储细节。
- 相机操作统一经过 `CameraService`；每日快门资格统一经过 `ShutterGate`；每日命题统一经过 `PromptService`；照片文件统一经过 `PhotoStorageService`；图像处理统一经过 `ImageProcessingService`。
- 日期逻辑必须使用可注入的 `Clock`，禁止在业务代码中散布 `Date()`；日历键由 `DayKeyProvider` 生成。
- **最重要约束**：任何调用 `CameraService.capture()` 的代码，都必须先通过 `ShutterGate` 原子性核销当天快门资格；禁止从 View、ViewModel 或其他 Service 绕过该入口。

## 3. 数据、文件与并发规范

- SwiftData 保存元数据与相对路径，不保存大尺寸图片二进制；原图、缩略图和导出缓存分目录存储。
- 永久保留原始照片，滤镜和画质调整采用非破坏性参数；文件写入使用临时文件加原子移动。
- 删除作品后保留对应日期的快门消费记录；数据模型变更必须考虑迁移。
- `AVCaptureSession` 配置及启动不得阻塞主线程；快门核销必须串行化；UI 更新在 `@MainActor` 完成；禁止使用不受控的 `Task.detached` 绕过隔离。
- 日志不得输出照片内容、完整本地路径或其他敏感数据。

## 4. UI 与无障碍规范

- 使用 `TabView` 提供“灵光、快门、时光”三个一级入口，页面内使用 `NavigationStack`。
- 不能只通过颜色传达快门状态；关键按钮必须提供 VoiceOver 标签；支持 Dynamic Type、深色模式策略和减少动态效果。
- 不得增加 PRD 未要求的社交、排行榜或打卡惩罚功能。

## 5. 构建与测试命令

```bash
xcodebuild -project ios/Luminous.xcodeproj -list
xcodebuild -project ios/Luminous.xcodeproj -scheme Luminous -destination 'generic/platform=iOS Simulator' build
xcodebuild -project ios/Luminous.xcodeproj -scheme Luminous -destination 'platform=iOS Simulator,id=<SIMULATOR_UDID>' test
```

- 保持现有 Bundle ID、App Version、Build Number、Signing Team 与权限声明，不得擅自修改签名配置。
- 时间测试使用 `FakeClock`，相机测试使用 `MockCameraService`，文件测试使用独立临时目录；Mock 实现不得进入 Release 运行路径。
- 模拟器测试不能替代真实 iPhone 验证；真机验证清单见 `docs/ios/DEVICE_VALIDATION.md`。
