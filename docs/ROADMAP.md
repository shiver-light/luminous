# 灵光摄影开发路线图

## 1. 使用说明

本文是开发进度的唯一汇总入口。Codex 每完成一个阶段，应更新：

- 状态。
- 完成日期。
- 关键修改文件。
- 实际执行的构建和测试。
- 尚未验证的真机项目。
- 已知问题和下一步。

状态定义：

- `未开始`
- `进行中`
- `受阻`
- `已实现待验证`
- `已完成`

## 2. 当前概况

| 阶段 | 内容 | 状态 |
| --- | --- | --- |
| P0 | 工程与文档基线 | 已完成 |
| P1 | 设计系统和应用导航 | 已完成 |
| P2 | 每日命题 | 已完成 |
| P3 | 唯一快门状态机 | 已实现待验证 |
| P4 | 原生相机 | 已实现待验证 |
| P5 | 照片存储与显影 | 已实现待验证 |
| P6 | 滤镜与画质调整 | 已实现待验证 |
| P7 | 时光日历与作品详情 | 已实现待验证 |
| P8 | 设置、隐私与无障碍 | 已实现待验证 |
| P9 | 集成测试与真机验证 | 进行中 |
| P10 | TestFlight 与发布准备 | 未开始 |

## 3. P0 工程与文档基线

目标：建立可持续开发的 Xcode 工程、目录、规范和测试入口。

任务：

- [x] 创建 `docs/PRD.md`。
- [x] 创建 `docs/SHUTTER_STATE_MACHINE.md`。
- [x] 创建 `docs/UI.md`。
- [x] 创建 `docs/ROADMAP.md`。
- [x] 创建根目录 `AGENTS.md`。
- [x] 创建原生 SwiftUI iOS 工程。
- [x] 设置最低 iOS 版本为 17.0。
- [x] 创建 App、Features、Services、Repositories、Models 和 DesignSystem 目录。
- [x] 创建单元测试和 UI 测试 Target。
- [x] 建立 Debug、Release 和测试配置。
- [x] 添加相机和相册用途说明占位文案。
- [x] 完成首次模拟器构建。
- [x] 初始化 Git 并建立合理 `.gitignore`。

验收：

- Xcode 能打开工程。
- Simulator Debug 构建成功。
- 空测试套件可以运行。
- 文档中的名称、目标版本和产品规则一致。

完成日期：2026-12-08。已有 Xcode 模板工程和测试 Target；本阶段整理目录、最低系统版本、权限文案与 `.gitignore`。`xcodebuild -list` 确认 Luminous scheme；iOS Simulator Debug 构建成功；iPhone 15（iOS 17.4）上 6 项模板单元/UI 测试通过。测试结果包写入截图附件时有 Xcode 警告，测试进程退出码为 0。真机验证：P0 无。阶段提交：`8f03dc34aa7647b0cafb78ed5f752502427540b9`。

## 4. P1 设计系统和应用导航

目标：完成可运行的 UI 骨架。

任务：

- [x] 建立语义颜色、字体和间距 Token。
- [x] 创建“灵光、快门、时光”三个 Tab。
- [x] 创建设置页入口。
- [x] 使用仅限 Preview 的静态状态实现相机和空日历预览。
- [x] 支持 Dynamic Type 基础布局。
- [x] 添加关键控件 VoiceOver 标签。
- [x] 添加减少动态效果适配入口。

验收：

- 三个页面可以切换。
- 页面结构符合 `docs/UI.md`。
- 常用 iPhone 尺寸无明显裁切或遮挡。
- Mock 仅用于 Preview 和测试，不进入 Release 业务路径。

完成日期：2026-12-08。`ContentView.swift` 已实现三入口、基础主题、状态预览和设置导航；UI 测试覆盖三个 Tab 与设置入口。模拟器 Debug 构建成功；iPhone 15（iOS 17.4）定向 UI 测试退出码 0。减少动态效果与不同屏幕尺寸的人工视觉验收留待 P9。阶段提交：`f97565dda77fe47203859b45e3861f4b2f53f0f8`。

2026-12-09 文字样式调整：导航改为内联标题；首页日期改用中文格式，命题卡片去掉全大写英文标签；统一较轻的标题、正文和辅助文字层级，并提高浅色辅助文字对比度。iPhone 15 模拟器构建与导航 UI 测试通过；浅色、深色和无障碍大字号首页截图已人工检查，按钮未裁切。iPhone 13 Pro Max 签名 Debug 构建、覆盖安装和启动通过；其他页面的真机视觉验收仍待完成。调整提交：`e7b3124508ad6f33303a890aae4896a6d99179ba`。

2026-12-09 Editorial Minimalism 改版：首页改为左对齐品牌、数字日期、无边框命题与今日摄影展示区；按快门状态展示空画框、处理、待显影、真实照片、失败或删除状态。真实照片完整适配画框。底部保留三页 `TabView` 导航逻辑，以支持安全区域、选中反馈和减少动态效果的悬浮胶囊呈现。新增独立 Design System 与组件，首页通过现有仓库和存储服务读取今日照片，待显影时不读取图像。iPhone 15 完整模拟器测试 25 项中 24 项通过、1 项真机相机测试按预期跳过；iPhone SE 定向导航 UI 测试通过；Debug 与 Release 通用模拟器构建通过。已检查 iPhone 15 浅色/深色、iPhone SE 常规/无障碍大字号和相机页截图，未见导航遮挡；真机视觉、VoiceOver 与真实照片仍待验收。改版提交：`73df628d6db9fdd7d48347836bcc8092d0a9306c`。

## 5. P2 每日命题

目标：每天稳定生成一个不可更换的本地命题。

任务：

- [x] 定义命题模型。
- [x] 准备不少于 365 个中文命题及引导语（366 条）。
- [x] 实现 `PromptService`。
- [x] 实现可注入 `Clock` 和统一 `DayKeyProvider`。
- [x] 使用 SwiftData 保存每日命题。
- [x] 首页连接真实命题状态。
- [x] 添加离线、重启、跨日和时区测试。

验收：

- 同一天重复进入和重启后命题不变。
- 第二天获得独立命题。
- 没有刷新、替换或提前查看命题的入口。

完成日期：2026-12-08。`PromptService.swift`、`prompts.json`、`LuminousApp.swift` 和首页已接入本地命题持久化。模拟器构建成功；iPhone 15（iOS 17.4）单元测试退出码 0，覆盖同日、重新创建服务、跨日、闰日及时区。离线数据使用内置资源，无网络依赖。真机验证：P2 无。阶段提交：`2cefe4c3f9bc9606b5e759f483a41e34aedb1220`。

## 6. P3 唯一快门状态机

目标：在业务层保证一个本地自然日最多有一个有效捕获请求。

任务：

- [x] 定义每日快门记录和状态。
- [x] 实现串行化 `ShutterGate`。
- [x] 对日期键建立唯一约束。
- [x] 实现捕获令牌。
- [x] 实现令牌重复提交幂等返回消费记录，且不再次捕获。
- [x] 实现“先持久化核销，再允许捕获”。
- [x] 区分快门前失败和核销后失败。
- [x] 实现启动恢复和跨日处理。
- [x] 实现删除作品不恢复资格。
- [x] 使用 `FakeClock` 和 `MockCameraService` 测试。
- [x] 完成并发、恢复和日期边界测试。
- [x] 接入真实相机后审查工程中是否存在绕过入口（项目中唯一 `camera.capture()` 调用位于 `ShutterGate`）。

验收：

- 所有自动化场景满足 `docs/SHUTTER_STATE_MACHINE.md`。
- 十次并发请求只有一次通过。
- 核销保存失败时相机调用次数为零。
- 核销后任意失败都保持资格已消费。
- 删除作品和重启 App 不恢复资格。

实现日期：2026-12-08。`ShutterService.swift` 已包含 SwiftData 唯一日期记录、MainActor 串行核销及核销前后错误分类。iPhone 15（iOS 17.4）单元测试覆盖十次并发仅一次捕获、令牌幂等、写入失败前不调用相机、删除和重启后不可重拍、跨日新资格、相机未就绪与核销后失败。模型跨隔离边界使用不可变快照，SwiftData `ModelContext` 只在 MainActor 上访问；两次完整测试均通过。真机验证：未开始；因此状态为“已实现待验证”。阶段提交：`0987836bfbf536f6460f5689c78c420e546b10a9`；后续修正提交：`12af1465d7e069f15f78267213fb3db44d3feccd`。

## 7. P4 原生相机

目标：在真实 iPhone 上完成可靠的实时预览和单张捕获。

任务：

- [x] 实现 CameraService 协议和 AVFoundation 实现。
- [x] 将相机会话操作放到非主线程隔离上下文。
- [x] 实现权限申请和拒绝后的设置入口。
- [x] 实现后置相机预览。
- [x] 实现点击对焦和捏合变焦。
- [x] 实现闪光灯设置。
- [x] 实现方向与前后台处理代码，待真机验证。
- [x] 将唯一快门状态机接入真实相机。
- [x] 保留测试 Mock，不进入 Release 路径。

验收：

- 模拟器使用 Mock 验证业务流程。
- 真机预览、对焦、变焦、闪光灯和拍摄可用。
- 连续点击真机快门只捕获一次。
- 权限拒绝和相机未就绪不消费资格。

实现日期：2026-12-08。`CameraService.swift`、`CameraViewModel.swift` 与快门页已接入，快门页展示今日命题。2026-12-09 修复缩放缺少反馈的问题：捏合手势同步页面倍率，增加 1×、设备支持时的 2× 快捷按钮、倍率滑杆与读数。iPhone 15（iOS 17.4）全套模拟器测试和导航 UI 测试通过；iPhone 13 Pro Max（iOS 26.3）捏合 UI 测试通过，测试只验证取景页的倍率值随手势变化，不按快门。签名真机构建、覆盖安装和启动通过。实际画面变焦、对焦、闪光灯、方向、后台中断及真实快门仍需人工验证，因此阶段状态保持“已实现待验证”。阶段提交：`12af1465d7e069f15f78267213fb3db44d3feccd`；变焦修正：`8e2aeb90cad2fb0be599eea98cebf789e44621ef`。

2026-12-09 拍摄控件精简：闪光灯改为顶部闪电开关图标，1×/2× 改为圆形快捷键，精细倍率滑杆默认收起并可由当前倍率读数展开；VoiceOver 仍提供名称和状态。iPhone 15 模拟器构建与导航 UI 测试通过；iPhone 13 Pro Max 签名 Debug 构建、覆盖安装和启动通过。新版真机 UI 测试运行器连续两次在开启自动化模式时超时，未执行新控件断言；旧版捏合测试通过不能替代新版验收。新控件的目视检查与再次真机自动化验证待完成。调整提交：`9c5e5e1c28faba38f8c33bc2d6f44ec63183f08c`。

## 8. P5 照片存储与显影

目标：可靠保存原图和缩略图，并支持立即或延迟显影。

任务：

- [x] 设计原图、缩略图和缓存目录。
- [x] 使用临时文件和原子移动保存照片。
- [x] SwiftData 只保存路径和元数据。
- [x] 实现立即显影。
- [x] 实现延迟显影和 `revealAt`。
- [x] 实现本地通知提醒。
- [x] App 回前台与定时刷新时重新判断显影状态。
- [x] 待显影时日历和详情不提供缩略图或分享入口。
- [x] 在快门前检查明显的存储空间不足，处理文件异常。

验收：

- 重启后照片和显影状态一致。
- 通知被禁用不影响显影。
- 跨日待显影不影响新一天快门。
- 待显影阶段无法访问照片内容。

实现日期：2026-12-08。`PhotoStorageService.swift`、`Artwork`、显影状态与提醒已接入；测试覆盖原图字节不变、缩略图和跨日待显影不泄露。仍需真实拍摄、后台重启和低存储条件下的完整路径验证。阶段提交：`12af1465d7e069f15f78267213fb3db44d3feccd`。

2026-12-09 修正：快门页在今日资格已使用后恢复今日作品预览；作品未到 `revealAt` 时仅显示胶片占位和预计时间，达到时间后可在快门页刷新显示，重启后也能恢复。设备当前保存的延迟显影时间曾为 02:00，用户报告的拍摄约在 11:30；按 PRD，若拍摄当时同样设置为 02:00，则立即显影符合规则。拍摄当时的设置未能独立追溯，下一次真实延迟拍摄仍待验证。新增模拟器单元测试覆盖等待、到时和重启恢复。

## 9. P6 滤镜与画质调整

目标：提供不改变构图的非破坏性艺术调整。

任务：

- [x] 定义调整参数模型。
- [x] 实现基础胶片滤镜。
- [x] 实现曝光、对比度、饱和度、色温、锐度、高光和阴影。
- [x] 提供原图和调整效果对比。
- [x] 保存参数而不是覆盖原图。
- [x] 调整滤镜和滑杆时即时刷新详情预览。
- [x] 保存参数后更新时光日历的对应缩略图，重启后可复现。
- [x] 实现重置调整。
- [x] 实现导出调整后照片。
- [ ] 验证大图处理性能和内存。

验收：

- 原图文件校验值在编辑前后不变。
- App 重启后调整效果可以复现。
- 不出现裁剪、美颜或 AI 修改入口。

实现日期：2026-12-08。Core Image 服务、详情页调整、原图对比与导出已接入；单元测试证明处理后原始文件字节保持不变。修复胶片滤镜及滑杆必须点击“保存调整”才刷新预览的问题：详情使用缩小的预览源，参数变更后立即渲染并丢弃过期结果；保存仍只写入参数，导出继续使用完整原图。日历缩略图会读取已保存的参数渲染，保存后立即刷新当前月份，重新打开仍可复现。新增回归测试覆盖预览、缩略图和原图字节。iPhone 15（iOS 17.4）全套模拟器测试通过；iPhone 13 Pro Max（iOS 26.3）定向回归测试通过，签名 Debug 构建、覆盖安装与启动通过。实际作品的实时观感、大图性能和内存仍待人工验证。阶段提交：`12af1465d7e069f15f78267213fb3db44d3feccd`；实时预览与缩略图修正：`e8055c7675ece556baf5de8e09bb8c87a598821a`。

2026-12-09 界面调整：作品详情改为照片优先的图标工具栏；胶片和七项画质调整横向排列，选中调整项时只显示一条滑杆，保留即时预览、明确保存、原图对比、重置、导出与删除确认。图标提供 VoiceOver 标签。通用 iOS 模拟器构建、iPhone 15 全量测试（20 项通过、1 项真机相机测试按预期跳过）、iPhone 13 Pro Max 签名构建、覆盖安装和启动通过。真机编辑观感、VoiceOver 与大字号仍待目视验收。阶段修正提交：`8f91b6363166aeaa4faf678408a9539343914c07`。

2026-12-09 交互调整：详情页底部固定为左侧导出、中间调整、右侧删除；调整进入独立编辑页，左上取消、撤销、重做，右上保存。胶片切换按一步记录，滑杆一次拖动按一步记录；取消丢弃草稿，保存只更新非破坏性参数并刷新日历缩略图。新增单元测试覆盖撤销、重做、分支编辑清空重做、取消不落盘、保存后重开和原图字节不变。通用 iOS 模拟器构建和 iPhone 15 全量测试通过（21 项通过，1 项真机相机测试按预期跳过）；iPhone 13 Pro Max 签名构建、保留数据安装和启动通过。真机编辑布局与手势仍待目视验证。功能提交：`138f0710b12c39d89087e5c2a867fe7133fbf6d6`。

## 10. P7 时光日历与作品详情

目标：通过月份日历回顾历史摄影记录。

任务：

- [x] 实现七列月历布局。
- [x] 使用系统 Calendar 计算月份天数和起始星期。
- [x] 展示已显影、待显影、空白、失败和已删除状态文字。
- [x] 实现历史月份切换。
- [x] 禁止未来日期和历史补拍。
- [x] 实现作品详情页。
- [x] 实现系统分享和照片导出。
- [x] 实现删除二次确认和文件清理。
- [x] 删除后保留资格消费事实。

验收：

- 日期与缩略图正确对应。
- 月份切换不造成大量原图加载。
- 待显影状态不泄露内容。
- 删除作品后日期状态正确且不能补拍。

实现日期：2026-12-08。`LibraryViewModel.swift` 与月历、详情页已接入，详情页显示拍摄时间；待显影跨日和 28/29/31 天、不同起始星期的单元测试通过。尚需多屏幕尺寸的日历 UI 验收及大量照片性能测试。阶段提交：`12af1465d7e069f15f78267213fb3db44d3feccd`。

2026-12-09 作品详情操作修正：移除被一级导航遮挡的底部操作栏；右上角放调整入口及最右侧省略号菜单，菜单提供导出调整后、导出原图、分享、删除。导出使用系统文件保存界面，分享使用系统分享界面，删除保留二次确认。悬浮 Tab Bar 只出现在三个一级页面，详情与编辑页可完整显示照片和拍摄信息。iPhone 13 Pro Max 真机已显影作品详情截图检查通过，菜单四项的 UI 自动化断言通过；iPhone 15 全套模拟器测试 26 项中 24 项通过、2 项按条件跳过；iPhone SE 两项一级导航 UI 测试通过。Debug/Release 模拟器构建、真机签名构建、保留数据覆盖安装与启动均通过。导出、分享和删除的实际操作未在真机执行。提交：`f24b856f5bc6775ace37a1b8072dca57273506e1`。

2026-12-09 年月导航与月历修正：年月标题展开行内浮层，可选历史年份与月份，今月按钮和重复点击「时光」返回本月；前后箭头及左右滑动共用年月状态，禁止未来月份。2026 年 10 月首周 1–3 日在 iOS 26 真机的懒加载网格中消失，已改为固定七列、按周排列，并使横屏月历可滚动。新增年月切换、跨年、闰年、时区及真机首日 UI 回归测试。iPhone 13 Pro Max 真机首日、年月浮层和日历左右滑动定向 UI 测试通过；iPhone 15（iOS 17.4）完整模拟器测试 33 项中 31 项通过、2 项按条件跳过；Release 通用模拟器构建通过。真机 VoiceOver、跨实际零点及大量照片月份性能仍待验证。功能提交：`e5eef0653e3b804ec58ecb5003f3afc503a0d958`。

## 11. P8 设置、隐私与无障碍

目标：完成用户可配置项、隐私说明和核心无障碍体验。

任务：

- [x] 实现延迟显影开关和时间设置。
- [x] 实现通知和唯一快门提醒设置。
- [x] 实现导出偏好和存储空间页面。
- [x] 完成相机、相册和通知权限文案。
- [x] 编写 App 内隐私说明。
- [ ] 完成 VoiceOver 核心流程的人工验收。
- [x] 在 iPhone 15 模拟器检查首页 Accessibility Extra Large 字号；其他页面待验收。
- [ ] 验证减少动态效果。

验收：

- 设置只影响约定范围内的后续拍摄。
- 拒绝非必要权限仍能使用其余功能。
- 核心流程可以使用 VoiceOver 完成。

实现日期：2026-12-08。设置、权限用途说明、隐私文案和导出缓存清理已接入。iPhone 15 模拟器深色模式首页截图已检查并修复主按钮文字对比度；浅色模式 Accessibility Extra Large 首页检查无裁切，内容可滚动。数据库无法打开时展示错误页，保留本地数据。VoiceOver、其他页面大字号与减少动态效果尚需人工验收。阶段提交：`12af1465d7e069f15f78267213fb3db44d3feccd`；视觉修正：`35477b6d72371c20364dc88997b08a10c67c3380`。

2026-12-09 修正：显影设置显示完整的 24 小时制 `HH:mm`，并明确提示设定时间之后拍摄会立即显影；快门就绪状态也显示当前设定时间和本次拍摄将立即或延迟显影。新增设置页 UI 回归测试。真机字体与 VoiceOver 表现仍待人工检查。

2026-12-10 Editorial Minimalism 设置重构：移除白色圆角卡片与传统导航栏，改用 `ScrollView` + `EditorialSettingsComponents`（`EditorialPageHeader`、`EditorialSectionHeader`、`SettingsNavigationRow`、`SettingsToggleRow`、`SettingsValueRow`、`SettingsActionRow`、`EditorialFooter`）与五个编号章节。合并显影时间为 `HH:mm` 等宽数字行及底部原生 24 小时制 `DatePicker` Sheet，延迟显影关闭时折叠子项并保留原配置。简化拍摄提示文案；异步计算本机占用与导出缓存大小（空缓存直接提示）；独立「隐私与权限」（读取真实相机/相册/通知权限状态）和「关于灵光摄影」（读取 Bundle 实际版本）子页面。iPhone 15 模拟器 34 项单元测试（含 `SettingsViewModel` 缓存清理与灵感模式测试）通过，6 张浅色模式截图（`docs/screenshots/settings/`）已视觉核验。

## 12. P9 集成测试与真机验证

目标：确认完整业务闭环和异常恢复能力。

任务：

- [x] 在 iPhone 15 模拟器运行全部单元测试和 UI 测试。
- [ ] 完成冷启动、后台、锁屏和崩溃恢复测试。
- [ ] 完成跨零点、月末、年末和时区变化测试。
- [ ] 完成长时间照片积累后的日历性能测试。
- [x] 在 iPhone 15 和 iPhone SE 模拟器运行导航 UI 测试；人工视觉检查待完成。
- [ ] 验证设备旋转、存储不足和相机中断。
- [ ] 检查隐私权限和日志。
- [ ] 关闭所有 Release Mock 和调试入口。

验收：

- 无阻塞发布的崩溃和数据一致性问题。
- 唯一快门不存在已知绕过入口。
- 真机验证清单全部记录结果。

2026-12-08 验证：iPhone 15（iOS 17.4）完整模拟器测试 17 项连续两次通过，iPhone SE（第 3 代）导航 UI 测试通过，Debug 与 Release 模拟器构建通过。真机适配后的导航 UI 测试在 iPhone 15 再次通过。已连接并配对 iPhone 13 Pro Max（iOS 26.3）；用户在 Xcode 工程中设置开发团队后，指定设备的签名 Debug 构建、安装和命令行启动通过。真机测试初次受钥匙串授权影响，改为单线程 `build-for-testing` 后通过；随后 `test-without-building` 及结果包确认导航 UI 测试 1 项、单元测试 11 项成功。该 UI 测试不按快门，也不证明实时画面。相机等真机功能仍待验证。相机方向已改为 iOS 17 旋转协调器，Release 构建无编译警告。真机验证清单见 `docs/DEVICE_VALIDATION.md`；签名 Archive、TestFlight 和发布验收未执行。最近功能修正提交：`0c428c44ac36d5837ea7dc0dd95761632a368820`。设备状态记录提交：`ea42d456058d71be2915e1cd7066ab0874acffda`；签名安装及 UI 测试适配提交：`241714e8048a2fc151648dc078ffc3341e297ed9`；真机启动及测试签名记录提交：`3e567aa2f7a0525bffc3f3352ccb650b539cd43a`；真机自动化验证提交：`671e49052bf4dfaafd0b93f79c4295e945137428`。

2026-12-09 验证：`xcodebuild -list`、通用 iOS 模拟器 Debug 构建、iPhone 15（iOS 17.4）完整模拟器测试均通过；新增显影设置 UI 测试及快门页今日作品恢复单元测试通过，真机相机 UI 测试在模拟器按预期跳过。iPhone 13 Pro Max（iOS 26.3）签名 Debug 构建、保留数据安装及命令行启动通过。真实照片在“快门”页的呈现、下一次 20:00 延迟显影、后台与锁屏行为仍待人工验证，不能据此将 P5 或 P9 标记为已完成。功能修正提交：`39704f40ec52ceccab97b0b78b596c4b4bb7bff6`。

2026-12-09 UI 改版验证：iPhone 15（iOS 17.4）25 项测试中 24 项通过、1 项真机相机测试按预期跳过；iPhone SE（第 3 代，iOS 17.4）新增首页与导航 UI 测试通过。Debug/Release 通用模拟器构建通过。浅色、深色、紧凑屏幕、无障碍大字号及相机页截图已人工检查；首页截图保存在 `docs/screenshots/`。真实 iPhone 的相机布局、今日照片和辅助功能仍待验证，P9 状态保持进行中。

2026-12-09 新版真机交付：iPhone 13 Pro Max（iOS 26.3）签名 Debug 构建、保留数据覆盖安装、启动均通过；首页与悬浮导航定向 UI 测试 1 项通过，未触发快门。真机实际画面、照片呈现、VoiceOver 和延迟显影仍待人工验收，P9 状态保持进行中。本次记录提交：`0437fd45d64872d66db1817e1a16704eebb7b7b3`。

2026-12-09 作品详情修正验证：iPhone 13 Pro Max 已显影作品详情页 UI 测试通过，右上角调整和菜单可见，菜单含导出调整后、导出原图、分享、删除；截图确认详情不再出现底部悬浮导航，命题和拍摄时间未被遮挡。iPhone 15（iOS 17.4）完整模拟器测试 26 项中 24 项通过、2 项按预期跳过。真机导出、分享、删除实际操作和辅助功能仍待人工验证。

## 13. P10 TestFlight 与发布准备

目标：生成可分发测试版本并准备 App Store 材料。

任务：

- [ ] 确定正式 Bundle ID 和签名 Team。
- [x] 制作 1024 × 1024 App 图标；启动体验待真机检查。
- [ ] 完成版本号、构建号和 Release 配置。
- [x] 准备本地隐私说明与商店描述、关键词草案；对外政策地址及 App Privacy 核对待办。
- [ ] 准备商店截图。
- [ ] Archive 并验证签名。
- [ ] 上传 TestFlight。
- [ ] 收集内测反馈并修复阻塞问题。

验收：

- TestFlight 构建可以安装并完成完整业务流程。
- 商店材料与实际功能一致。
- 不宣称本地方案具备无法实现的严格防作弊能力。

发布草案见 `docs/RELEASE.md` 与 `docs/PRIVACY.md`。图标已通过 Release 模拟器资源构建；正式签名与上传待开发团队信息和真机验收。准备工作提交：`dd042007e17dcd290b41c8005798ac80b9b745e8`。

## 14. P11 灵感模式

状态：已实现待验证（2026-12-09）。

步骤：

1. [x] 更新 PRD、UI 和快门状态机规范，确定旧记录按随机模式读取、偏好次日生效、未确认自选命题在资格核销前拒绝。
2. [x] 扩展每日记录与偏好存储，保持旧数据库与作品文件。
3. [x] 接入拍摄前业务校验、首页三种状态、设置入口及作品详情。
4. [x] 覆盖持久化、并发、跨日、三模式唯一快门和历史记录测试。
5. [x] 构建、全量测试、模拟器截图与真机旧数据升级验收；真机三模式拍摄体验仍待验证。

验证：iPhone 15（iOS 17.4）全量模拟器测试 39 项中 37 项通过、2 项按条件跳过，Debug 与 Release 模拟器构建通过。独立临时 SQLite 数据库重开后候选集合不变；10 个并发命题确认仅一个成功；未确认时相机捕获次数和资格记录均为零；三种模式分别只可核销一次。iPhone 13 Pro Max（iOS 26.3）保留数据覆盖安装、启动、旧作品详情与灵感设置页 UI 测试通过。模拟器设置页、自选首页和自由首页截图见 `docs/screenshots/`，三处均已目视检查。旧数据库真实升级后的旧作品可读；真机三模式实际拍摄、后台跨零点及 VoiceOver 待验证。规范提交：`c980d4dbe6bdaf31b5a4b4c63587bce2e13f2d5f`；数据与快门集成：`8e4a6ab98f334564b126f15c5bb57bcecb84f831`；界面与设置：`a93797c475c9306616ef77ef4c94d7c0aa39d1a7`。

## 15. P12 Debug 快门重置入口

状态：真机自动化回归通过，取景镜像目视检查待完成（2026-12-11）。仅供本机调试，Release 构建不包含此入口及重置方法。

- [x] 1991-11-01、2002-04-29、1966-06-09、1965-05-21、2023-11-05 任一日期连续点击 10 次显示调试菜单；其他日期不触发。
- [x] 菜单提供「重置今日快门与作品」和「重置今日灵感主题」；后者保留今日实际模式，已拍摄时拒绝重抽。
- [x] 用户确认后只清理今日快门、今日作品元数据及原图／缩略图，保留今日灵感模式和历史日期记录。
- [x] 单元测试、模拟器 UI 测试及 Release 构建复验；重置后可再次核销今日资格，首页刷新并在下次进入相机时重新准备。
- [x] 真机完成拍摄、隐藏菜单重置及再次进入相机；日志确认旧实现中重置回调会在日历页提前启动相机，并与重新进入相机的多个 `prepare()` 和旧视图 `stop()` 交错。
- [x] 修复后前后摄切换、实拍、Debug 重置与再次实拍通过真机自动化复验；前后摄切换瞬间的取景画面仍待人工目视检查。

验证：iPhone 15（iOS 17.4）完整模拟器测试 41 项中 39 项通过、2 项按条件跳过；其中 Debug 菜单 UI 测试验证前 9 次不出现、第 10 次出现且取消无数据改动。临时数据库与文件测试验证只删除今日快门、今日作品和文件，昨日记录保留，可再次核销。Release 模拟器构建通过，二进制未检出重置入口文字。iPhone 13 Pro Max 本轮测试时设备状态为 unavailable，尚未执行新入口的真机验证。功能提交：`29d70ebe4dba16c46ca320d03dd12b86cfe1a705`。

2026-12-11 真机诊断：iPhone 13 Pro Max（iOS 26.3）实际捕获成功且今日资格已核销；调试入口重置后可再次捕获。一次重置日志出现“日历页预启动相机 → 切回相机时三次并发准备 → 旧页面停止会话”的竞态，另观察到拍摄后第一次 `stopRunning()` 返回时会话仍在运行，离页后第二次停止才结束。已改为重置后清除相机缓存状态、只在相机页准备会话并串行处理重复准备请求；修复后的真机复测待执行。Xcode 15.3 对 iOS 26.3 的 XCTest UI 自动化在启用 automation mode 时超时，签名安装与直接启动正常；真机路径采用人工操作和 Debug 状态日志验证。

补充防护：正在捕获或处理照片时，Debug 重置入口明确拒绝删除快门记录，避免重置与文件保存交错。前后摄切换时先排空旧输入的视频帧并更新前置镜像状态，再提交新输入配置；镜像设置放在输入配置完成后，并短暂遮住旧取景帧，避免先翻转旧前置画面。iPhone 13 Pro Max（iOS 26.3）真机 `testPhysicalCameraCanCaptureAgainAfterDebugReset` 通过：使用内存数据库和临时照片目录完成前后摄切换、两次真实捕获及中间重置，不触碰个人作品。模拟器 Debug 构建、相关相机状态测试通过。彩蛋编译隔离和 Gallery 滚动测试修复提交：`8b79deb`；相机修复提交：`1cb78a3`。

## 16. P13 多维灵感系统（Theme P1–P6）

状态：进行中（2026-12-10）。保留现有三种灵感模式和快门服务。

| 阶段 | 内容 | 状态 |
| --- | --- | --- |
| Theme P1 | 类型模型、资源加载、旧数据兼容及权重配置 | 已完成 |
| Theme P2 | 880 条分类内容与资源校验 | 已完成 |
| Theme P3 | 14 类 Full／Compact／Detail 视觉组件 | 已完成 |
| Theme P4 | 加权抽取、90 日去重、特别灵光、三候选多样性 | 已完成 |
| Theme P5 | 首页、相机、显影状态和历史详情集成 | 已完成 |
| Theme P6 | 测试、模拟器截图、真机与布局验收 | 进行中 |

各阶段通过构建和相关测试后更新验证结果并提交；现有工作区的 Xcode 签名改动和 ZIP 不纳入提交。

Theme P1（2026-12-10）：`PhotoPrompt` 扩展可选类型、分类及结构化视觉参数；`DailyPrompt` 新增可选完整快照，旧记录按 poetry 读取；统一资源校验、权重与有限回退引擎已建立。通用 iOS 模拟器 Debug 构建和两项新增单元测试通过，旧命题快照在资源更名后保持不变。真机旧库升级与完整回归留在 P6。

Theme P2（2026-12-10）：`scripts/build_themes.py` 从 `Resources/Themes/` 对应的 14 类策划清单生成分类 JSON，并汇总到现有打包资源 `prompts.json`，避免触碰用户已有 Xcode 工程签名修改。内容数量严格为 200/50/80/40/30/30/50/40/20/30/50/100/60/100，总计 880；其中 6 条为特别灵光。新增运行时资源解析及数量、ID、HEX、视觉字段单元测试通过；主题文案仍需真实用户内容审校。

Theme P3（2026-12-10）：新增统一的 `InspirationThemeView`，提供 Full、Compact、Detail 三种尺寸；颜色、双色、几何、单字、数字、光影、情绪、质感、视角、限制、对照、物件和编辑式文字各有独立的 SwiftUI 视觉形式，含 14 类图库预览。通用 iOS 模拟器 Debug 构建通过，14 类 Compact 离屏渲染测试通过。实际首页及不同字号截图留在 P5/P6 核对。

Theme P4（2026-12-10）：分类权重、3% 特别灵光、90 日 ID 去重、昨日类型避让、三候选类型多样性及资源不足时的有限回退已接入 `PromptService`。可注入伪随机源的统计和确定性单元测试通过；10,000 次抽样中各组均出现且权重偏差在测试阈值内。通用模拟器构建通过，真机长期分布仍需观察。

Theme P5（2026-12-10）：首页按当日模式与快门状态共用 Full／Compact／Detail 渲染；自选候选可预览并二次确认，相机展示主题类型与名称，历史详情从每日快照读取主题视觉信息。色彩主题补充结构化色名与 HEX，几何图形使用对应矢量路径；未改动快门核销或显影规则。通用模拟器构建及 iPhone 15 全量测试通过（47 项，45 通过、2 项按条件跳过）。功能提交：`271c94c051b98bb6ef86b4563354766a294b3f23`。

Theme P6（2026-12-10，进行中）：14 类主题及真实随机／自选首页已在 iPhone 15（iOS 17.4）截图，另以 iPhone SE（第三代）辅助字号检查三候选布局并修复紧凑色块色值换行。iPhone 15 全量测试 47 项中 45 通过、2 项按条件跳过；新增 14 类 × Full／Compact／Detail 渲染与色名资源测试 2 项通过。Debug 和 Release 通用模拟器构建通过；连接的 iPhone 13 Pro Max（iOS 26.3）Debug 签名构建、保留数据安装及启动通过。真机旧库内容逐条核对、实拍／待显影／已显影屏幕截图和相机／显影物理验收未执行；不消耗用户今日唯一快门进行自动拍摄。主题文案仍需内容审校。模拟器验证与截图提交：`512e69b850e1321b0b58deb4bb2958fdd8d6cb4f`。

Theme P6 内容复核（2026-12-10）：修正三处跨类重名，全库 880 个标题均唯一；补充 `special.json` 六条特别主题资源、黄金分割矢量图与特别灵光截图。资源生成脚本和测试同时校验全库去重。发现 5 个 iOS 17 不支持的物件图标后改为自绘矢量线稿，并用资源测试核查全部 100 个物件图标、离屏渲染测试覆盖 5 种自绘线稿。修正后 iPhone 15 全量回归 47 项中 45 通过、2 项按条件跳过、无失败；Release 通用模拟器构建通过。最新版本再次在 iPhone 13 Pro Max 上完成签名构建、保留数据覆盖安装和启动。内容修正提交：`f4b3be4aaa17c14a2bd263db9e6388baa03f7feb`。其余人工验收项仍按上一段保留。

## 17. P14 相机界面重构与摄影控制升级

状态：已实现待真机验证（2026-12-10）。

- [x] 更新 `docs/CAMERA_SYSTEM.md`、`docs/UI.md` 与 `docs/PRD.md`。
- [x] 新增 `LuminousCameraTheme` 墨黑与香槟金语义色彩、`CameraModels`（能力查询与控制状态）、`CameraParameterDial` 通用刻度组件、`CameraOverlayView`（九宫格、水平仪、四角对焦框、AE/AF 锁定、倒计时）与 `MotionLevelMonitor`。
- [x] 升级 `CameraService`（虚拟多摄发现与用户倍率映射、闪光灯三态、点击对焦与 AE/AF 锁定、EV、WB、手动 ISO/快门速度、手动对焦 MF、前后摄像头切换及后台 `CIContext` 实时胶片滤镜预览）。
- [x] 升级 `CameraViewModel` 与沉浸式 `CameraView`（隐藏相机页 Tab Bar、顶部主题展示、统一倍率选择器、互斥参数面板、三列底部快门区与真实显影时间提示）。
- [x] 新增单元测试（倍率映射与钳位、切换摄像头状态重置、参数控制与取消定时不消耗快门）与 UI 截图测试（`docs/screenshots/camera/` 共 8 张）。
- [x] 2026-12-10 新增模块化 `FilmEngine`（`FilmProfile`、`CubeLUTLoader`、`FilmEngine`）与首款即时成像胶片 `Classic 600`（`1760 × 2140` 相纸、`1540 × 1580` 成像区、`#F6F3EB` 相纸底色、持久 `filmSeed` 确定性颗粒与低频显影不均匀、取景比例框、实时预览及可选 60 秒显影动画）。
- [x] 2026-12-11 升级为 **Polaroid Classics 经典即时成像系统**（Phase 1–7）：新增 `SX-70`（1972 · Classic `1769×2150`）、`600`（1981 · Classic `1769×2150`）、`Spectra`（1986 · Spectra `2060×2040`）、`Type 669`（Peel-Apart `2160×1660`）四款 JSON 配置、`FilmClassics.metal` GPU 亮度相关颗粒与显影纹理着色器、`PaperRenderer` 解耦相纸系统、Debug `FilmLabView`、相机 `FILM STOCK` 同源渲染预览选择器（默认 `600` 并记住上次选择）、各胶片模拟显影时长（60s/45s/15s）与 Type 669 滑动揭开撕拉片交互、完整参数快照持久化与瞬间档案 `PAPER` 展示。
- [ ] 真机验证：多摄物理切换、连续变焦平滑度、EV/WB/ISO/快门速度/MF 实际成像、实时滤镜帧率与 Polaroid Classics 实拍显影观感仍待真实 iPhone 验收。

## 18. P15 瞬间档案（Moment Archive）

状态：已实现待真机与 WeatherKit 能力验证（2026-12-10）。

- [x] 新增 `docs/MOMENT_ARCHIVE.md` 规范，并更新 `docs/PRD.md`、`docs/UI.md`。
- [x] 新增 `MomentMetadata` 数据模型（`archiveNumber`、`MomentMetadata`、8 方位/钟点映射、`PerspectiveCategory`、`WeatherMetadata`、`SolarMetadata`、`LunarMetadata`、`CameraEXIFMetadata`、`LocationMetadata`、`MomentArchiveSettings`）及 `Artwork` 可选迁移字段（`archiveNumber`、`momentData`）。
- [x] 新增 `Services/Archive/`：`EXIFExtractor`、`SolarPositionCalculator`（离线太阳轨迹/光照时段/极昼夜安全）、`LunarPhaseCalculator`（离线 8 种月相）、`CameraOrientationService`（前后摄像头光轴转换、近垂直 `>78°` 省略、真北/磁北区分）、`MomentLocationService`（仅 `WhenInUse`）、`WeatherMetadataService`（WeatherKit 异步补全与 `.unavailable` 降级）、`MomentMetadataService`。
- [x] 重构 `PhotoDetailView`（正面欣赏）、`PhotoFullScreenView`（双指/双击缩放全屏欣赏）、`MomentSummaryView`（最多三列动态摘要）、`MomentArchiveView`（背面档案页：缩略图头部、罗盘/天气/光与天际/姿态/EXIF/位置动态隐藏与连续编号）、`MomentArchiveVisuals`（矢量罗盘、太阳轨迹、月相、姿态线稿）及 `MomentShareRenderer`（纯净照片去 GPS、摄影作品相卡、瞬间档案长图）。
- [x] 新增 `MomentArchiveSettingsScreen`（7 项默认隐私开关、系统位置权限状态、WeatherKit/地理编码披露与历史位置清理）并接入 `SettingsViews`。
- [x] 2026-12-10 瞬间摘要自适应布局优化：`MomentSummarySelector` 支持 P1–P8 离线优先候选选择（方向、天气、光照、姿态、月相、焦距、快门、ISO），3 项三列 / 2 项双列 / 1 项合并入「瞬间档案」右侧 / 0 项隐藏，配套微型矢量罗盘、光轴姿态与月相图标。
- [x] 单元测试：48 项 `LuminousTests` 全部通过（含方向/钟点/前后摄光轴、太阳位置与极昼、8 种月相、持久化与清理历史位置、GPS 元数据清除、默认设置、P1–P8 摘要优先级与 3/2/1/0 项离线渲染）。
- [ ] **阻塞项（WeatherKit）**：当前工程与开发者账号未配置 `com.apple.developer.weatherkit` Entitlement/Capability，无法直接获取真实 WeatherKit 天气，已降级为 `.unavailable` 并自动隐藏天气章节（不伪造数据，不阻塞拍摄）。
- [ ] **待真机验证**：真机传感器罗盘/姿态方向精度、实际拍摄后 EXIF 读出、WeatherKit Capability 启用后的天气补全，以及有实拍照片时的 `PhotoDetailView` / `MomentArchiveView` / 分享模板真机视觉验收。

## 19. P16 首页拍摄完成状态视觉重构

状态：已实现待真机实拍验证（2026-12-10）。

- [x] 更新 `docs/UI.md` 与 `docs/ROADMAP.md` 中首页三态信息层级与自适应照片容器规范。
- [x] 重构 `TodayPhotoStage`：移除 `pendingReveal` 与 `revealed` 的墨绿色（`filmSurface`）填充背景，待显影改为暖白纸张细线占位，已显影通过 `AdaptiveRevealedPhotoView.fittedSize(for:availableWidth:maxHeight:)` 按最终渲染尺寸等比自适应，支持竖幅、横幅、正方形及 Polaroid / Instax 相纸且不裁剪、不拉伸、不添加双重相框。
- [x] 重构 `InspirationScreen` 三态布局：未拍摄保持完整灵感体验；待显影聚焦纸张占位与预计时间；已显影呈现杂志式 `TODAY'S FRAME / 今日作品`，以当日命题作为衬线作品标题（自由模式显示「无题」），搭配 `HH:mm · 类型 / TYPE` 注释与轻量 `↗` 入口直接跳转 `PhotoDetailView`，底部保留「今天的世界，已被收藏。」。
- [x] 新增单元测试（`testAdaptiveRevealedPhotoSizingAcrossFormats`、`testHomeStatesOffscreenRendering`），46 项 `LuminousTests` 全部通过；目视检查 `docs/screenshots/home/` 下 5 张离屏渲染截图（竖幅、横幅、Polaroid、Instax、待显影）。
- [ ] **待真机验证**：在真实 iPhone 完成实际拍摄、延迟显影倒计时到达及重启恢复后的首页实拍三态体验与小屏/大字号动态布局验收。

## 20. 当前未决事项

- [ ] 确定正式 Bundle ID。
- [ ] 确定用于正式发布的开发者账号类型和 Team ID；当前仅验证了用户选择的真机开发团队。
- [ ] 确定 App 中文正式名是否固定为“灵光摄影”。
- [ ] 确定默认显影时间是否固定为 20:00。
- [ ] 确定删除作品是否同时允许从“最近删除”恢复；当前规则为 App 内不可恢复。
- [ ] 确定深色模式 V1 是否完整支持，或仅保证系统外观下可读。

## 18. 下一步验证与发布准备

1. 在真实 iPhone 上逐项执行 `docs/ios/DEVICE_VALIDATION.md`，修复发现的相机、方向、后台和照片存储问题。
2. 完成 VoiceOver、大字号、减少动态效果及大图内存验收。
3. 确定正式 Bundle ID 和签名 Team；制作 App 图标与商店素材后执行签名 Archive 和 TestFlight。
4. 在以上验收完成前，P3–P8 保持“已实现待验证”，不得标记为发布就绪。

## 21. 双平台 Monorepo 目录重构（iOS / Android）

状态：已完成工程目录、公共资源与文档重构（2026-12-11）。

- [x] 将现有完整 iOS 工程迁移至 `ios/`（`ios/Luminous.xcodeproj`、`ios/Luminous/`、`ios/LuminousTests/`、`ios/LuminousUITests/`），保留原有 Bundle ID、版本号、签名团队与未提交的用户工作区修改。
- [x] 预留 `android/` 目录与架构文档（`android/README.md`、`docs/android/ARCHITECTURE.md`），记录本机环境检查结果（未配置 Gradle/ADB PATH 与 `ANDROID_HOME`），未擅自确定正式 `applicationId`、`minSdk`、`targetSdk` 或初始化空壳工程。
- [x] 建立 `shared/` 公共资源目录（`inspiration/`、`film/`、`paper/`、`design/`、`schemas/`、`testdata/`、`manifest.json`）及 `scripts/sync_shared.py`（SHA-256 校验与 `--check` 防漂移）。
- [x] 将 iOS 专属文档迁移至 `docs/ios/`（`DEVICE_VALIDATION.md`、`RELEASE.md`），新增 `docs/ARCHITECTURE.md`，更新根目录 `README.md` 与 `.gitignore`。
- [x] 建立分级 `AGENTS.md`（根目录、`ios/`、`android/`、`shared/`）。
- [ ] **Android 后续待办**：确认 Android SDK 环境与正式发布配置后，初始化 Gradle Kotlin DSL 工程并接入 `scripts/sync_shared.py --platform android`。

## 22. Android 迁移 Phase 1（工程初始化与基础架构）

状态：已完成（2026-12-11）。

- [x] 输出迁移分析与成像方案：`docs/android/MIGRATION_PLAN.md`、`docs/android/IMAGING_MIGRATION.md`。
- [x] 初始化标准原生 Android 工程（`android/`）：Gradle 9.1.0 Wrapper、AGP 8.13.0、Kotlin 2.1.20、Compose BOM 2025.05.00、Version Catalog (`gradle/libs.versions.toml`)、开发占位 `applicationId = "app.luminous.dev"`、`minSdk = 26`、`compileSdk/targetSdk = 35`。
- [x] 接入 `shared/` 公共资源：Gradle `syncSharedResources` 任务在 `preBuild` 自动调用 `scripts/sync_shared.py --platform android`，`SharedAssetLoader` 加载 880 条命题、4 款胶片与 3 种相纸模板。
- [x] 建立 Compose 设计系统（`LuminousTheme`、`LuminousTypography`、`LuminousSpacing`、`FloatingTabBar`）与 6 个基础路由占位页（`Home`、`Camera`、`Journal`、`PhotoDetail`、`MomentArchive`、`Settings`）。
- [x] 验证通过：`./android/gradlew -p android :app:assembleDebug :app:testDebugUnitTest :app:lintDebug`（BUILD SUCCESSFUL，生成 20M Debug APK），`python3 scripts/sync_shared.py --check` 双端一致。
- [ ] **尚未验证项**：当前环境无已创建的 Android AVD（`~/.android/avd` 为空），未执行模拟器启动、Compose UI 测试与实机截图；等待用户确认后进入 Phase 2。

## 23. Android 迁移 Phase 2（核心状态机、灵感日历与设置）

状态：已完成核心逻辑与 UI 构建验证（2026-12-11）。

- [x] Room 数据库与 DataStore 偏好：`LuminousDatabase`、`ShutterRecordEntity`、`DailyPromptEntity`、`ArtworkEntity`、`UserPreferencesRepository`。
- [x] 核心状态机与命题系统：`ShutterGate`（`Mutex` 串行化、捕获前原子核销、失败/删除不恢复资格、跨天 `pendingReveal` 不占今日资格、中断恢复）与 `PromptService`（`InspirationEngine` 分类权重/90 天去重/3% 特殊灵光、自选模式次日生效与确认锁定）。
- [x] 页面接入：`HomeScreen`（未拍摄/待显影/已显影/已消耗四态与自选确认弹窗）、`JournalScreen`（7 列月历网格、月份切换与回到本月）、`SettingsScreen`（灵感模式、显影方式与时间、默认胶片、瞬间档案隐私开关）。
- [x] 验证通过：`./android/gradlew -p android :app:assembleDebug :app:testDebugUnitTest :app:lintDebug`（BUILD SUCCESSFUL；10 项单元测试全部通过：3 项 `PromptAndCalendarTest`、2 项 `SharedContractUnitTest`、5 项 `ShutterGateTest`）。
- [ ] **尚未验证项**：当前环境仍无可用 Android AVD，未执行模拟器启动与界面交互测试；等待用户确认后进入 Phase 3（CameraX 相机与原子照片存储）。

## 24. Android 迁移 Phase 3（CameraX 相机、原子存储与延迟显影通知）

状态：已完成构建、单元测试与模拟器 UI 导航验证（2026-12-11）。

- [x] 原子照片存储与延迟显影：`PhotoStorageService`（`originals/`、`thumbnails/`、`exports/` 分目录临时文件原子写入）、`RevealScheduleCalculator`（立即/延迟/晚拍立即揭晓）与 `RevealNotificationScheduler` / `RevealNotificationWorker`（`WorkManager` 通知）。
- [x] 相机与传感器：`CameraXController`（CameraX `Preview` + `ImageCapture`、前后置切换、闪光灯、缩放、点击对焦与 `CameraCapturing` 接口）、`MotionLevelMonitor`（`SensorManager` 水平仪）、`CameraViewModel`（严格通过 `ShutterGate.capture` 原子核销后捕获）与 `CameraScreen`（深色取景器、权限引导、胶片选择与快门按钮）。
- [x] 权限声明：仅在 `AndroidManifest.xml` 声明实际使用的 `CAMERA` 与 `POST_NOTIFICATIONS`。
- [x] 验证通过：
  - `./android/gradlew -p android :app:assembleDebug :app:testDebugUnitTest :app:lintDebug`（BUILD SUCCESSFUL，12 项单元测试全部通过：新增 `StorageAndDevelopmentTest` 2 项）。
  - 在 `Medium_Phone_API_37.0`（Android 17）模拟器完成冷启动安装与 `:app:connectedDebugAndroidTest`（`LuminousNavigationUiTest` 1 项通过；已升级 `espresso-core` 至 `3.7.0` 适配 API 37）。
- [ ] **待真机验证**：真实手机 CameraX 实拍成片、前后置方向与闪光灯、传感器水平仪精度以及后台 `WorkManager` 延迟显影通知触达；等待用户确认后进入 Phase 4（OpenGL ES 3.0 胶片与相纸渲染引擎）。

## 25. Android 迁移 Phase 4（OpenGL ES 3.0 胶片引擎、相纸合成与作品详情编辑）

状态：已完成构建与单元测试验证（2026-12-11）。

- [x] OpenGL ES 3.0 胶片模拟引擎：`FilmGlRenderer`（离屏 EGL + `#version 300 es` 片段着色器，复刻 `FilmClassics.metal` 的多尺度亮度颗粒、低频显影不均、撕拉边、5 点色调曲线、色温补偿、高光/暗部偏色与暗角）与 `FilmEngine`（Aspect-Fill 裁切、预览/全分辨率调度与回退保护）。
- [x] 相纸合成引擎：`SplitMix64`（确定性 64 位伪随机）与 `PaperRenderer`（底色、`SplitMix64` 颗粒微纹理、边框压痕、斜角高光与撕拉外框）。
- [x] 作品详情与非破坏性编辑：`PhotoDetailViewModel`、`PhotoDetailScreen`（曝光/对比度/饱和度/色温非破坏性滑杆、撤销/重做、保存、删除不恢复资格、`FileProvider` 无 GPS 分享导出）。
- [x] 首页与日历联动：`HomeScreen` 已显影状态展示含相纸成片，`JournalScreen` 已显影日期展示裁切后的成像区域缩略图。
- [x] 验证通过：`./android/gradlew -p android :app:assembleDebug :app:testDebugUnitTest :app:lintDebug`（BUILD SUCCESSFUL，15 项单元测试全部通过：新增 `FilmEngineAndPaperTest` 3 项）。
- [ ] **待真机验证与下阶段**：在真实设备与标准样片上对比 iOS `FilmEngine` 与 Android `FilmGlRenderer` 的成像一致性；等待用户确认后进入 Phase 5（`MomentArchive` 瞬间档案：方向罗盘、离线太阳/月相、EXIF、可选位置/天气与长图分享）。

## 26. Android 迁移 Phase 5（瞬间档案、离线天文/EXIF 与长图分享）

状态：已完成核心功能构建与单元测试验证（2026-12-11）。

- [x] 瞬间档案数据与离线算法：`MomentMetadata`、`LunarPhaseCalculator`（与 iOS 同源 29.53 天朔望月）、`LightPeriodClassifier`、`ExifExtractor`（`ExifInterface` 提取焦距/光圈/快门/ISO/机型）。
- [x] 拍摄记录与存储清理：`CameraViewModel` 拍摄时自动生成连续 `archiveNumber` 与 `momentJson`；`SettingsViewModel` / `SettingsScreen` 支持查看占用空间并一键清理临时导出缓存。
- [x] 瞬间档案页与长图导出：`MomentArchiveViewModel`、`MomentArchiveScreen`、`MomentShareCardRenderer`（渲染 1080×1640 杂志式瞬间档案长图，无 GPS 并通过 `FileProvider` 分享）。
- [x] 验证通过：`./android/gradlew -p android :app:assembleDebug :app:testDebugUnitTest :app:lintDebug`（BUILD SUCCESSFUL，18 项单元测试全部通过：新增 `MomentArchiveTest` 3 项）与 `python3 scripts/sync_shared.py --check`（双端一致）。
- [ ] **待真机验证与发布准备**：在真实 Android 手机上验证 CameraX 实拍成片、OpenGL ES 胶片成像与 iOS 样片一致性、瞬间档案长图分享、延迟显影通知及确定正式 `applicationId` / 签名 Keystore。

## 27. iOS「时间的例外」彩蛋交互与信笺文案

状态：已完成构建、全量模拟器回归及真机定向 UI 验证（2026-12-11）。
功能提交：`f4a6775`（`feat(ios-easter-egg): refine time exception and cinematic quotes`）。

- [x] 保留五个 Debug 触发日期、连续十次点击及原有重新曝光／重选主题二次确认和数据范围；彩蛋仍不进入 Release 运行路径。
- [x] 加入本地原创机械时钟音效、7–9 次渐进式日期晃动及 7–10 次触觉反馈；反馈参数集中配置，动画只作用于单元格内部。
- [x] 将信笺弹窗移至 App 顶层，在整屏安全区域居中，遮罩覆盖导航及底部栏；参照 Android 结构，缩短留白、改用轻字重标题、细线右箭头与自适应操作行。
- [x] 四句电影感文案按首次固定、后续随机且不连续重复的规则选取；上次文案 ID 保存到本地偏好，一次展示期间保持固定。
- [x] iPhone 15 模拟器三主题弹窗、四句文案及长句旋转 UI 测试通过；三主题截图保存于 `docs/ios/screenshots/`。
- [x] iPhone 13 Pro Max（iOS 26.3）签名构建、十次触发及关闭 UI 测试通过；真机截图已保存。测试中未执行实际重置，以保护今日照片。
- [x] `xcodebuild test` iPhone 15 模拟器全量回归通过（含原有核心业务、四句文案及三主题 UI 测试）；Debug 与 Release 模拟器构建通过。
- [ ] 真机人工听感、静音开关、触觉幅度、Reduce Motion、VoiceOver 和大字号体验仍需按 `docs/ios/DEVICE_VALIDATION.md` 核对。

## 28. iOS THE EXCEPTION · Cinematic Interlude

状态：设计与代码已提交（2026-12-11）；按用户指示停止后续测试，最终版本尚未重新验收。
功能提交：`313f7f1`（`feat(ios-easter-egg): adopt cinematic interlude design`）。

- [x] 保留原有五个 Debug 日期、十次点击、机械音效、渐进式晃动、触觉反馈和两项业务二次确认。
- [x] 以 `THE EXCEPTION`、线条沙漏、独白、电影出处或矢量 L、逆转时钟与星芒、随机英文取消语重构弹窗；三外观局部色板与 Reduce Motion 降级已接入。
- [x] 收录 12 条独白和 6 条取消语；独立持久化 Shuffle Bag 实现轮内不重复、跨轮不连重、资源版本迁移和损坏回退。
- [x] Debug Gallery 复用正式组件预览文案、外观与动画，不执行真实重置或消费正式随机池。
- [x] 修改中途的 Debug 模拟器构建通过，iPhone 15 模拟器已启动 Gallery 检查暗房布局。
- [ ] 最终图形微调后的构建、自动化测试、216 组合布局渲染、三外观截图及真机体验未执行；用户要求直接提交。
- [ ] 公开发布前核实用户提供的电影台词、出处与使用授权。

## 29. Seasonal Development 季节显影系统（iOS & Android）

- [x] 建立跨平台统一配置 `shared/config/seasonal_development.json` 与测试向量 `shared/testdata/seasonal-development-cases.json`，并接入 `scripts/sync_shared.py`。
- [x] 双平台实现 `SplitMix64`、`SeasonalTemperatureSimulator`、`TemperatureProvider`、`TemperatureDevelopmentEngine` 与 `DevelopmentSnapshot`。
- [x] 接入 iOS（Core Image + Metal `seasonalDevelopmentKernel`）与 Android（OpenGL ES 3.0 `FilmGlRenderer`）图像渲染管线，仅作用于 Polaroid 相纸成像区域，`standard` 与 18–25℃ 完全保持原样。
- [x] 完成快门快照冻结、设置页「季节显影」二级页面（适配三套主题）、瞬间档案 `DEVELOPMENT` 分组、作品详情轻量摘要、iOS 首次显影动画温度联动与双平台 Debug 对比预览。
- [x] Android `assembleDebug` / `testDebugUnitTest` / `lintDebug` / `assembleRelease` 与 iOS `LuminousTests`（含 `SeasonalDevelopmentTests`）在模拟器构建并测试通过；生成 6 组温度对比图。
- [ ] 真机实拍（含 WeatherKit 真实气温获取与 Android Debug 对比页面实机人工视觉核验）待真机手测确认。

## 30. 灵感主题「偶然的散步」（`walk` / `A LITTLE FURTHER`）

- [x] 在 `shared/inspiration/themes/walk.json`、`scripts/build_themes.py` 与 `shared/inspiration/weights.json` 中新增 10 个子类型 × 10 条共 100 条散步指令及 40+ 种路线图形变体（总主题数 980），并同步至 iOS 与 Android。
- [x] 双平台实现统一 ViewBox `120 × 90` 矢量组件 `WalkingRouteArtwork`（适配 Editorial / Botanical / Darkroom 三套主题），在 Full 首次展示提供一次性轻量绘制动画（尊重减少动态效果），Compact / Detail 与历史页面保持静态。
- [x] 接入双平台 `InspirationEngine` 权重（`6%`）、三选一去重、不连续两天出现与最近 3 次子类型避重。
- [x] 接入三选一页面、首页、确认弹窗、作品详情、瞬间档案及 Debug 预览，补充双平台单元测试并生成三套外观预览图。

## 31. 跨日摄影 Across Time（半格 `halfFrame` & 双重曝光 `doubleExposure`）

- [x] 建立跨平台配置 `shared/config/across_time.json` 与 200 组双联命题库（`shared/inspiration/themes/half_frame.json` 100 组 + `shared/inspiration/themes/double_exposure.json` 100 组），接入 `scripts/sync_shared.py`。
- [x] 双平台实现 `AcrossTimeWork` 状态机、SwiftData `AcrossTimeWorkRecord` 与 Room DB v2 迁移 `MIGRATION_1_2`、`PairedPromptRepository`、`AcrossTimeCoordinator`，并与 `ShutterGate` 集成每日唯一快门与跨日/时钟回拨防护。
- [x] 实现双平台 `HalfFrameRenderer`（3:4 × 2 -> 3:2 `#171816` 经典画幅、`01A`/`01B`、双日日期与分格季节显影）与 `DoubleExposureRenderer`（`-0.45/-0.55 EV` 线性曝光补偿 + `Screen`/`Lighten`/`ExposureBlend` + `0.78` 高光膝盖 + 单次胶片/季节/相纸渲染）。
- [x] 完成相机 `FORMAT` 切换面板、半格 Day 2 第一格参考缩略图、双曝 Day 2 `Ghost / Live / Clear` 实时预览、首页/三选一/日历关联/详情/瞬间档案 `01`/`02` 双记录、导出命名与「时间的例外」彩蛋 Day 1/Day 2 重置兼容。
- [x] 补充双平台单元测试（`AcrossTimeTests.swift` / `AcrossTimeTests.kt`）、生成半格与双曝对比图、输出 `docs/ACROSS_TIME.md` 与 `docs/DOUBLE_EXPOSURE.md`。
- [ ] 真机实拍与双平台 UI 交互（含 Day 2 实时双曝取景叠加、半格参考大图与跨自然日切换）待真机手测确认。

## 32. CHROMA · 一日一色（iOS & Android）

- [x] 建立跨平台配置 `shared/config/chroma_analysis.json` 与 16 分类 × 16 色共 256 色中英文诗意名称库 `shared/colors/chroma_palette.json`，接入 `scripts/sync_shared.py`。
- [x] 双平台实现确定性 `OKLab` 转换、直方图最远点 K-Means 聚类、四项评分（`0.45 / 0.25 / 0.20 / 0.10`）、最近邻名称匹配以及月度/年度代表色聚类聚合（`ChromaAnalyzer`、`ChromaPalette`）。
- [x] 完成持久化与迁移：iOS `Artwork.chromaData` + `AcrossTimeWork` 扩展；Android Room DB v3 `MIGRATION_2_3`（`artworks.chromaJson`）+ `ChromaCoordinator` 后台单并发渐进分析与彩蛋重置清理。
- [x] 完成首页微型色块、瞬间档案 `CHROMA` 横向色卡（长按复制 HEX + 无障碍朗读）、`COLOR ECHO`、半格双记录与双曝 `01 / 02 / FINAL` 展示、时光日历 `350ms` 溶解切换、月度代表色及 `12×31` 年度色谱。
- [x] 完成双平台 Debug 色彩分析预览、单元测试（`ChromaTests.swift` / `ChromaTests.kt`）、界面渲染预览图与 `docs/CHROMA.md` 文档更新。
- [ ] 真机长列表滚动、大量历史照片渐进分析与三套外观主题真机目视验收待真机手测确认。

## 33. macOS 本地服务器、Cloudflare Tunnel 与移动端网络基础设施（Phase 1 & Phase 2）

- [x] 在 `server/` 建立 Go 1.22 + Gin + PostgreSQL 17 + GORM + `golang-migrate` 服务端工程，提供 `/health`、`/ready`、`/api/v1/version`、`/api/v1/ping`、`/api/v1/time`、统一 JSON 错误、`LocalStorage` / `S3Storage` 抽象与 `luminous healthcheck` 子命令。
- [x] 在 `server/Dockerfile` 与 `deploy/` 建立多阶段容器构建、PostgreSQL 17 + Migrate + API + Cloudflare Tunnel Compose 编排与 macOS 运维/备份脚本，并在 `shared/api/openapi.yaml` 维护接口契约。
- [x] 在 iOS 与 Android 实现独立网络层（`APIClient` / `ServerHealthService`）及仅 Debug 可见的「服务器连接」调试页面（严格保持 Local First，仅手动触发探测；Release 构建隐藏入口）。
- [x] 输出 `docs/SERVER.md`、`docs/SERVER_API.md`、`docs/DATABASE.md`、`docs/DEPLOYMENT_MACOS.md`、`docs/CLOUDFLARE_TUNNEL.md`、`docs/SERVER_ROADMAP.md` 并更新 `docs/PRIVACY.md`。
- [ ] Docker 容器运行时启动、PostgreSQL 实库迁移以及通过 Cloudflare Tunnel（`https://dev-api.shiverlight.date`）的公网端到端实测待本地启动 Docker Desktop 并配置 Tunnel Token 后验证。

## 34. App Store 宣传截图

- [x] 核对当前 iOS 页面和 Apple 截图尺寸；建立 `marketing/app-store/` 双语 1320 × 2868 视觉预览与可重复渲染脚本。
- [x] 检查预览 PNG 尺寸与无透明通道。
- [ ] 待视觉方向确认后，在隔离模拟器中采集六个功能的完整真实页面，加入授权摄影素材和独立测试数据，完成正式上传文件与逐张审核。

## 35. BETWEEN US · 第一阶段 Partner 前台事件同步与全局通知

- [x] 修复 Go 服务端 `GET /api/v1/sessions/together/current` 在 PostgreSQL 模式下直接读取数据库（只读不建新会话），补充 `together_consistency_test.go` 验证 `revision` 递增与幂等保护。
- [x] 统一双端 `TogetherCoordinator` 轮询策略（`invitationPending` `4s`、等待选题 `4s`、拍摄中 `8s`、上传同步 `10s`、完成后 `30s`、已绑定周期校验 `pairing/status`、后台暂停、回前台及断网恢复立即刷新）。
- [x] 实现跨平台 `PartnerEventTracker` 状态差异事件识别、去重、本人操作屏蔽与 `PartnerEventTrackerTest` 单元测试。
- [x] 实现全局应用内通知 Banner（iOS 透传 `UIWindow` `PassthroughPartnerBannerHost` / Android 根级 `GlobalPartnerBannerOverlay`），覆盖首页、相机、日历、设置与 Partner 面板，支持 3s 自动消失与上滑关闭。
- [x] 第二阶段：接入 iOS 原生 APNs、Android 极光推送（JPush）及 Go 服务端 `push_outbox` 异步推送分发，详见下节。

## 36. BETWEEN US · 第二阶段 iOS APNs + Android 极光推送 + Go 服务端事件通知

- [x] 安全隔离 `push_info/` 与 `.p8` 私钥（加入 `.gitignore` 与 `server/.dockerignore`），扩展 `deploy/.env.prod.example` 与 `deploy/compose.prod.yaml` 只读挂载 `/run/secrets`。
- [x] 新增迁移 `000015_push_outbox_and_tokens`，扩展 `device_push_tokens` 状态字段并建立 `push_outbox` 异步重试队列；实现 Go `APNsProvider`（HTTP/2 + ES256 JWT 缓存刷新）、`JPushProvider`（定向 `registration_id`）、`push.Service` 与 `push.Worker`（5s/15s/60s/300s 退避、无效 Token 自动禁用、解绑取消旧事件），并注入 `pairing`、`session`、`photosync`、`album` 与 `./luminous push test` CLI。
- [x] iOS 接入 `LuminousAppDelegate` + `UNUserNotificationCenterDelegate` + `PushNotificationManager`（运行时识别 `embedded.mobileprovision` `aps-environment`、前台 `willPresent` 抑制系统通知防重复、冷/热启动跳转与设置状态反馈）。
- [x] Android 接入极光推送 `cn.jiguang.sdk:jpush:5.9.2`（`LuminousApplication`、`LuminousJPushReceiver`、`JCollectionAuth.setAuth` 隐私合规初始化、`POST_NOTIFICATIONS` 权限、`luminous_partner` 通知渠道、ProGuard 规则、冷/热启动跳转与前台去重）。
- [x] 补充双端 Debug Push Diagnostics、`docs/PUSH_NOTIFICATION.md` 与 `docs/PUSH_DEPLOYMENT.md`。
- [ ] 腾讯云实库迁移部署与 iOS TestFlight / Android Release（含荣耀厂商通道）双机交叉真机推送验收待人工配置凭据后完成。

## 37. 双人摄影作品展示、瞬间档案与自动相纸系统（2026-12-19）

- [x] 修复 Partner 照片 180pt/180dp 固定高度裁切与直接解码问题，改为基于 `TogetherPhotoRenderMeta`（含 Polaroid 预设、非 Polaroid 预设参数调整与自动相纸快照）异步渲染并使用 `AdaptiveRevealedPhotoView` / `AdaptiveArtworkView` 按原比例完整展示。
- [x] 统一 `TogetherComposedManifest`（`composerVersion = 2`）覆盖 `samePrompt` / `halfFrame` / `doubleExposure` 三种模式，记录双方原始帧、`photoId`、`shotAt`、渲染快照及多维度缓存失效校验。
- [x] 修复 `HalfFrameRenderer`（分格保留各自胶片色彩但不叠单张相纸，统一输出单张半格底片边）与 `DoubleExposureRenderer`（原片混合后统一应用一次胶片与相纸渲染）。
- [x] 单题摄影首页改用 `01 / ME` · `02 / YOU` 横向翻页（时间印记仅保留在 ME 页），并在瞬间档案新增 `BETWEEN US · 彼此` 章节（`00 / TOGETHER` 或 `00 / DOUBLE EXPOSURE`、`01` / `02` 完整作品、时间差 `01h 16m apart` 及全屏缩放翻页）。
- [x] 新增 `shared/paper/auto_paper.json` 与 `PAPER / 相纸` 设置项（默认关闭，支持 `Classic` / `Minimal` / `Gallery` 三套基于短边比例的非裁切扩边相纸），保持历史作品与拍立得/半格原生相纸不受影响。
- [x] 补充双端单元测试与文档记录；真机双人联调与视觉走查待真机实拍确认。

## 38. 双人摄影跨平台协议、作品翻页、主题分配与上传压缩优化（2026-12-19）

- [x] Phase 1：统一 `TogetherCaptureMode.parse` / `resolve` 解析 `"single"`（兼容历史 `"samePrompt"`）、`"halfFrame"`、`"doubleExposure"`，消除双端 `samePrompt` 与 `single` 混用。
- [x] Phase 2：服务端 `X-Render-Meta` 上限提升至 8192 字节并在超限时返回 HTTP 400 `render_meta_too_large`；双端统一 `canonicalFilmId` 映射、生成/解码 `Int64` 范围及历史 `UInt64` 边界 `renderSeed`，并实现逐字段容错反序列化。
- [x] Phase 3：单幅首页显影门控改用 `TogetherProgressResolver.isRevealed && partnerAllowed`；移除详情页固定 3 帧限制，支持点击 `ME` / `YOU` 精确跳转与 Partner 只读保护。
- [x] Phase 4：实现跨平台 `CapturePromptResolver`，统一首页与相机左上角双人/个人命题、子任务与 `colorPair` 色块展示。
- [x] Phase 5：首页双主题与 `colorPair` 增加固定 `01` / `02` 顺序的 `01 / ME` · `02 / YOU` 任务标识及真实色块描边。
- [x] Phase 6：新增 `SharedPhotoUploadPolicy` 与 `SharedPhotoUploadProcessor`，实现按摄影形式等比缩放、不放大、单次解码后自适应压缩及 EXIF/GPS 剥离。
- [x] Phase 7：半格与双曝合成统一使用 `A_shared` / `B_shared` 共享副本输入；新增 `PartnerRenderCacheKey` 多维度缓存失效机制，移除首页主线程解码。
- [x] Phase 8：更新双端真实协议回归测试与规则文档；双真机交叉实拍走查待真机安装后执行。

## 39. 设置页面信息架构重构与视觉布局优化（2026-12-19）

- [x] Phase 1：重构 iOS `SettingsViews.swift` 与 Android `SettingsScreen.kt` 一级目录为 `01 / PERSONAL` 至 `05 / INFORMATION`（Debug 增加 `06 / DEVELOPER`），统一 `chevron.right` 跳转箭头与单行长昵称截断。
- [x] Phase 2：整合 `个人资料`（`ProfileSettingsView` / `ProfileSettingsScreen`）、`外观` 与 `序言`（点击标题预览与开关分离 + TalkBack 语义）。
- [x] Phase 3：抽离独立 `显影` 二级页面（`01 / REVEAL`、`02 / FILM DEVELOPMENT`），重组 `瞬间档案` 为 `01 / CAMERA`、`02 / LIGHT & SKY`、`03 / LOCATION`、`04 / MANAGEMENT`，并统一 `灵感模式` 次日生效提示。
- [x] Phase 4：抽离独立 `胶片与相纸` 二级页面，基于 `shared/paper/auto_paper.json` 比例实现 `Classic` / `Minimal` / `Gallery` 真实留白微型预览。
- [x] Phase 5：移除 `BetweenUsViews.swift` / `BetweenUsScreens.kt` 内重复的「摄影提醒」开关，整理 `01 / PARTNER`、`02 / TOGETHER`、`03 / SHARING` 与低饱和警示「解除拍摄关系」。
- [x] Phase 6：独立 `存储管理`（真实总占用与导出缓存状态、「无需清理」态）、`开发者工具`（Debug）、修订 `隐私与权限` 过期文案并补全 `关于灵光` Version + Build 展示。
- [x] Phase 7：同步更新 `docs/UI.md`、`docs/PRD.md`、`docs/ROADMAP.md` 并完成双端构建与单元测试。
