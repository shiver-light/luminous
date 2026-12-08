# 灵光摄影（Luminous）Codex 开发规范

## 1. 项目目标

灵光摄影是一款原生 iOS 限制型摄影 App：每天随机获得一个摄影命题，每个自然日只有一次有效快门机会，照片最终进入个人摄影日历。

产品口号：

> 每天一个命题，一次快门，一首无字的诗。

开始开发前必须阅读：

- `docs/PRD.md`
- `docs/SHUTTER_STATE_MACHINE.md`
- `docs/UI.md`
- `docs/ROADMAP.md`

发生冲突时，产品规则优先级如下：

1. `docs/PRD.md` 中的明确产品规则。
2. `docs/SHUTTER_STATE_MACHINE.md` 中的快门一致性规则。
3. `docs/UI.md` 中的视觉和交互规则。
4. 本文件中的工程约束。

不得自行改变核心产品规则。发现冲突或无法验证的需求时，先记录问题并向用户说明。

## 2. 技术基线

- 平台：iOS
- 最低版本：iOS 17.0
- 语言：Swift
- UI：SwiftUI
- 相机：AVFoundation
- 图像处理：Core Image
- 数据持久化：SwiftData
- 文件存储：FileManager
- 本地通知：UserNotifications
- 测试：Swift Testing 或 XCTest，UI 测试使用 XCUITest
- 架构：Feature-first、MVVM、Service/Repository 分层
- V1 不使用服务器、登录系统或第三方统计 SDK

优先使用 Apple 原生框架。引入第三方依赖前必须说明必要性、许可证和替代方案。

## 3. 建议目录结构

```text
Luminous/
├── App/
├── DesignSystem/
├── Features/
│   ├── Inspiration/
│   ├── Camera/
│   ├── Development/
│   ├── Calendar/
│   ├── PhotoDetail/
│   └── Settings/
├── Models/
├── Services/
├── Repositories/
├── Resources/
└── Utilities/
LuminousTests/
LuminousUITests/
docs/
```

按现有 Xcode 工程结构调整目录，不得为了匹配建议结构进行无意义的大规模移动。

## 4. 架构边界

- SwiftUI View 只负责展示和转发用户操作。
- View 不得直接访问 `AVCaptureSession`、SwiftData `ModelContext` 或文件系统。
- ViewModel 负责页面状态和用例编排，不直接实现底层相机或存储细节。
- 相机操作统一经过 `CameraService`。
- 每日快门资格统一经过 `ShutterGate` 或 `ShutterService`。
- 每日命题统一经过 `PromptService`。
- 照片文件统一经过 `PhotoStorageService`。
- Core Image 调整统一经过 `ImageProcessingService`。
- 数据读写通过 Repository 或明确的数据访问边界完成。
- 日期逻辑必须使用可注入的 `Clock`，禁止在业务代码中散布 `Date()`。
- 日历日期键由统一的 `DayKeyProvider` 生成。

最重要的工程约束：

> 任何调用 `CameraService.capture()` 的代码，都必须先通过 `ShutterGate` 原子性核销当天快门资格；禁止从 View、ViewModel 或其他 Service 绕过该入口。

## 5. 唯一快门规则

- 可以无限次打开相机、预览、构图、对焦和调整拍摄前参数。
- 权限拒绝、相机不存在、相机未就绪等快门触发前错误不消耗资格。
- 真正请求相机捕获前，必须先持久化核销当天资格。
- 核销失败时禁止触发相机。
- 相机捕获一旦开始，当天资格不可恢复。
- 捕获失败、编码失败、文件保存失败、图像处理失败均不能恢复资格。
- 删除照片不能恢复资格。
- App 崩溃、强制退出或重启不能恢复资格。
- 连续点击或并发请求只能有一个成功核销。
- 拍摄资格记录和照片文件记录必须分离。
- 昨日待显影作品不能占用今日资格。
- 状态转换及恢复规则以 `docs/SHUTTER_STATE_MACHINE.md` 为准。

不得使用以下方式冒充唯一快门实现：

- 仅禁用快门按钮。
- 仅在内存中保存布尔值。
- 拍摄成功后才记录资格。
- 删除图片时同时删除资格记录。
- 使用 `sleep` 防止重复点击。

## 6. 数据与文件规则

- SwiftData 保存元数据和文件路径，不保存大尺寸图片二进制。
- 原图、缩略图和导出缓存分目录存储。
- 永久保留原始照片，滤镜和画质调整采用非破坏性参数。
- 文件写入使用临时文件加原子移动，避免半写入文件。
- 删除作品后保留对应日期的快门消费记录。
- 数据模型变更必须考虑迁移；不能以删除本地数据库作为开发修复方案。
- 日志不得输出照片内容、完整本地路径或其他敏感数据。

## 7. 并发与线程

- `AVCaptureSession` 配置及启动不得阻塞主线程。
- 快门核销必须串行化，优先使用 actor。
- UI 状态更新在 MainActor 上完成。
- 禁止通过不受控的 detached task 绕过 actor 隔离。
- 所有异步流程都要处理取消、超时、后台切换和对象释放。

## 8. UI 规范

- 使用 `TabView` 提供“灵光、快门、时光”三个一级入口。
- 页面内使用 `NavigationStack`。
- 设计规范和状态页面以 `docs/UI.md` 为准。
- 不能只通过颜色传达快门状态。
- 关键按钮必须提供 VoiceOver 标签。
- 支持 Dynamic Type、深色模式策略和减少动态效果。
- 相机页面首先保证取景和快门可靠性，再增加装饰效果。
- 不得增加 PRD 未要求的社交、排行榜或打卡惩罚功能。

## 9. 错误处理

- 使用可识别的业务错误类型，避免向 UI 泄漏底层系统错误。
- 权限错误必须给出设置入口和明确说明。
- 拍摄资格已消费但照片失败时，页面必须诚实展示，不得显示“今日仍可拍摄”。
- 存储不足、数据库写入失败、相机中断、应用进入后台都要有明确状态。
- 不得静默吞掉影响资格、照片或显影状态的错误。

## 10. 测试要求

每项核心业务必须具备自动化测试，至少覆盖：

- 同一天命题稳定不变。
- 当天只能核销一次快门。
- 十次连续点击只触发一次捕获。
- 多个并发请求只有一个成功。
- App 重启后资格保持正确。
- 跨日后产生新的独立资格。
- 权限拒绝和相机未就绪不消耗资格。
- 相机捕获开始后的失败仍消耗资格。
- 删除作品不恢复资格。
- 延迟显影跨日不影响新一天拍摄。
- 月末、年末、闰年和时区变化。
- 图像调整不覆盖原图。

测试规则：

- 时间测试使用 `FakeClock`，禁止依赖真实等待。
- 相机测试使用 `MockCameraService`，并验证调用次数。
- 文件测试使用独立临时目录。
- 测试不得依赖执行顺序。
- Mock 实现不得进入 Release 运行路径。
- 模拟器测试不能替代真机相机验证。

## 11. Codex 工作流程

执行开发任务时：

1. 阅读相关需求和现有实现。
2. 检查工作区状态，保留用户已有修改。
3. 将工作拆分为可以独立构建和验证的小步骤。
4. 直接实现，不只给出示例代码或建议。
5. 每完成一个阶段运行构建和相关测试。
6. 修复由本次修改造成的构建或测试错误。
7. 更新 `docs/ROADMAP.md` 的状态、验证结果和未决事项。
8. 汇报修改文件、测试结果、真机待验证项和已知限制。

不得：

- 删除核心限制以使测试通过。
- 用空实现、静态假数据或永久 Mock 宣称功能完成。
- 擅自修改签名、证书、Team ID 或 Bundle ID。
- 提交密钥、证书、Provisioning Profile 或个人账号信息。
- 未经确认执行破坏性 Git 操作。

## 12. 构建与验证

根据工程实际 Scheme 和可用模拟器调整命令。至少执行：

```bash
xcodebuild -list
xcodebuild -scheme Luminous -destination 'generic/platform=iOS Simulator' build
xcodebuild -scheme Luminous -destination 'platform=iOS Simulator,id=<SIMULATOR_UDID>' test
```

相机功能必须额外在真实 iPhone 上验证：

- 权限首次申请与拒绝后恢复。
- 实时预览、对焦、缩放、方向和闪光灯。
- 唯一快门连续点击。
- 拍摄中进入后台或锁屏。
- 文件保存、延迟显影和次日资格。

## 13. 当前状态

当前仓库已有 Xcode 工程与功能实现。模拟器构建和测试已执行；真机相机及发布验收仍待完成。实际开发进度以 `docs/ROADMAP.md` 为准。
