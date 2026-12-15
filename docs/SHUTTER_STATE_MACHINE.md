# 每日唯一快门状态机

## 1. 目的

本文定义“每天只能按下一次有效快门”的状态、事件、持久化顺序和异常恢复规则。它是快门业务逻辑的唯一详细规范。

状态机解决的不是按钮是否可点击，而是以下不变量：

> 对于同一个本地自然日，最多只能有一次相机捕获请求通过资格核销并进入捕获阶段。

## 2. 设计边界

- 状态机按本地自然日独立记录。
- 每个日期键最多存在一条每日快门记录。
- 快门资格和照片文件是两个不同事实。
- 照片不存在不代表资格未使用。
- UI 状态不能作为资格判断依据。
- 所有捕获入口必须经过同一个串行化业务入口。
- V1 为本地方案，对修改系统时间、清除数据和重装只能尽力识别，不能承诺完全防作弊。

## 3. 日期定义

### 3.1 日期键

使用当前用户日历和本地时区生成稳定日期键：

```text
YYYY-MM-DD
```

日期键由统一的 `DayKeyProvider` 生成。业务代码不得自行格式化日期。

### 3.2 拍摄日期归属

拍摄记录归属于“资格成功核销时”的日期键，而不是照片文件保存完成时的日期。

例如 23:59:59 核销，00:00:01 保存完成，该作品仍属于前一天；新一天仍拥有独立资格。

### 3.3 时间变化

- 时区变化后，首页按当前本地日期查询资格。
- 已有记录的日期键和作品归属不回写。
- 应保存绝对核销时间和创建时使用的时区标识，便于诊断。
- 检测到系统时间明显回拨时，可以记录风险提示，但 V1 不阻止正常使用。

## 4. 持久化状态

| 状态 | 含义 | 今日是否还能拍摄 |
| --- | --- | --- |
| `available` | 当天尚未核销；通常由无记录推导，不一定持久化 | 是 |
| `reserving` | 正在原子核销资格，短暂内部状态 | 否 |
| `capturing` | 资格已持久化核销，相机捕获已获准开始 | 否 |
| `processing` | 已收到捕获结果，正在编码或保存 | 否 |
| `pendingReveal` | 文件已保存，等待延迟显影 | 否 |
| `revealed` | 作品已经可以查看 | 否 |
| `failedConsumed` | 捕获已经获准开始，但后续失败；资格仍已消费 | 否 |
| `deleted` | 曾完成拍摄，但作品已被用户删除 | 否 |

说明：

- `available` 优先由“当天不存在消费记录”推导。
- `reserving` 可以只存在于 actor 内部；如果持久化，启动恢复时按未成功核销处理。
- `capturing` 及之后均表示资格不可恢复。
- 删除不删除每日记录，只更新作品和每日记录的展示状态。

## 5. 事件

| 事件 | 前置条件 | 结果 |
| --- | --- | --- |
| `openCamera` | 权限允许、设备有相机 | 只启动预览，不消费资格 |
| `requestCapture` | 今日可用、相机已就绪 | 进入资格核销 |
| `claimSucceeded` | 数据库原子写入成功 | 进入 `capturing`，允许调用相机 |
| `claimRejected` | 今日已有消费记录 | 保持已有状态，不调用相机 |
| `claimFailed` | 数据库写入失败 | 回到 `available`，不调用相机 |
| `captureStarted` | 已成功核销 | 维持 `capturing` |
| `photoReceived` | 相机返回有效数据 | 进入 `processing` |
| `saveSucceededImmediate` | 文件保存成功且无需延迟 | 进入 `revealed` |
| `saveSucceededDelayed` | 文件保存成功且需要延迟 | 进入 `pendingReveal` |
| `postClaimFailure` | 核销后任一步骤失败 | 进入 `failedConsumed` |
| `revealTimeReached` | 当前时间达到显影时间 | `pendingReveal` → `revealed` |
| `deleteArtwork` | 存在作品 | 进入 `deleted`，资格不恢复 |
| `newLocalDay` | 当前日期键改变 | 新日期独立查询为 `available` |

## 6. 核心转换

```mermaid
stateDiagram-v2
    [*] --> Available
    Available --> Reserving: requestCapture
    Reserving --> Available: claimFailed
    Reserving --> Capturing: claimSucceeded
    Capturing --> Processing: photoReceived
    Capturing --> FailedConsumed: captureOrTimeoutFailure
    Processing --> Revealed: saveSucceededImmediate
    Processing --> PendingReveal: saveSucceededDelayed
    Processing --> FailedConsumed: encodeOrSaveFailure
    PendingReveal --> Revealed: revealTimeReached
    PendingReveal --> Deleted: deleteArtwork
    Revealed --> Deleted: deleteArtwork
```

新的一天不是对旧记录进行 `Available` 转换，而是为新的日期键查询一套独立状态。

## 7. 快门提交顺序

必须严格遵守：

1. UI 发出拍摄意图。
   自选灵感尚未确认命题时仍可相机预览；每日命题服务在资格核销时按当前日期键重新读取当天记录，未确认则拒绝拍摄且不消耗资格。随机及自由模式不增加快门次数。
2. CameraService 完成非消费型预检：权限、相机存在、会话可用、捕获输出就绪。
3. ShutterGate 在串行上下文中重新计算当前日期键。
4. 查询该日期是否已经存在消费记录。
5. 不可用则拒绝，不调用相机。
6. 可用则创建或更新为 `capturing`，生成唯一捕获令牌。
7. 持久化并确认保存成功。
8. 只有第 7 步成功后才能调用 `CameraService.capture()`。
9. 相机回调后推进 `processing`、`pendingReveal`、`revealed` 或 `failedConsumed`。

注：当用户处于跨日摄影（`Across Time`）待续拍状态时，`ShutterGate` 仍严格执行当日唯一快门约束；此外 `AcrossTimeCoordinator` 通过 `earliestSecondCaptureDate = nextDayKey(firstCaptureDate)` 确保第二次曝光必须在 `todayKey > firstCaptureDate && todayKey >= earliestSecondCaptureDate` 时才允许核销。

禁止顺序：

```text
先 capture → 得到照片 → 再记录资格
```

因为崩溃、并发或数据库失败会导致同一天多次捕获。

## 8. 什么情况消耗资格

### 8.1 不消耗

- 用户未授权相机权限。
- 设备没有可用相机。
- 相机会话尚未准备好。
- App 已进入后台且无法开始捕获。
- 数据库无法完成资格核销。
- 今日资格已经被其他请求占用。
- 用户只打开、关闭或切换相机预览。

这些错误必须发生在 `claimSucceeded` 之前。

### 8.2 消耗

资格记录已成功持久化为 `capturing` 后，以下结果都不恢复资格：

- 相机捕获超时。
- 相机返回错误。
- 捕获数据为空或损坏。
- HEIF/JPEG 编码失败。
- 原图或缩略图保存失败。
- SwiftData 后续作品记录更新失败。
- 滤镜或显影处理失败。
- App 在捕获过程中崩溃或被杀死。

产品上统一解释为：快门已经按下，但作品未能成功保存。

## 9. 并发与幂等

- `requestCapture` 由单一 actor 串行处理。
- 日期键设置唯一约束。
- 每次资格核销生成唯一 `captureToken`。
- 重复提交同一令牌返回已有结果，不再次调用相机。
- 不同令牌竞争同一日期时，只有第一个持久化成功。
- UI 按钮禁用只是体验优化，不是并发控制。
- ViewModel 被重复创建不能产生新的资格管理实例绕过限制。

## 10. 启动恢复

App 启动或回到前台时扫描未终结记录。

| 持久化状态 | 恢复行为 |
| --- | --- |
| `capturing` | 如果没有已保存作品，转为 `failedConsumed` |
| `processing` | 检查临时文件和正式文件；能完成则继续，否则转为 `failedConsumed` |
| `pendingReveal` | 文件存在且已到时间则转 `revealed`；未到时间保持 |
| `revealed` | 文件不存在则展示数据异常，不恢复资格 |
| `failedConsumed` | 保持，不自动重试相机 |
| `deleted` | 保持 |

恢复过程必须幂等，多次执行结果一致。

## 11. 跨日处理

- 前一天处于 `capturing`、`processing` 或 `pendingReveal`，不影响今天新的日期键。
- 前一天捕获结果在今天完成保存，仍属于前一天。
- 今日资格判断不能使用“是否存在任意待处理作品”，只能查询今日日期键。
- 显影任务按作品自身的 `revealAt` 判断，不依赖今日状态。

## 12. 删除处理

删除照片时：

1. 二次确认。
2. 标记作品删除并保存删除时间。
3. 删除原图、缩略图和导出缓存。
4. 每日记录保留并进入 `deleted`，或保留等价的 `hasConsumedShutter = true` 事实。
5. 日历显示“曾拍摄但作品已删除”。

任何情况下都不能因为文件不存在而推导今日可拍摄。

## 13. 延迟显影

- `pendingReveal` 只控制内容可见性，不控制资格。
- 显影前不得生成或展示可辨认内容的缩略图。
- 可以提前生成加密或受保护的原图文件，但 UI 和分享接口不可访问。
- 到达 `revealAt` 后由业务层转为 `revealed`。
- 本地通知仅提醒用户，不能作为状态转换的唯一来源。

## 14. 错误分类

建议业务错误分类：

- `permissionDenied`
- `cameraUnavailable`
- `cameraNotReady`
- `appNotActive`
- `alreadyConsumed`
- `claimPersistenceFailed`
- `captureFailed`
- `captureTimedOut`
- `encodingFailed`
- `storageFailed`
- `metadataPersistenceFailed`
- `recoveryFailed`

错误必须说明：是否已消费资格、用户可以执行什么操作、是否需要真机诊断。

## 15. 必须测试的场景

- 第一次资格核销成功。
- 当天第二次请求被拒绝。
- 十次快速点击仅调用一次相机。
- 十个并发请求仅一个成功。
- 权限拒绝不消费。
- 相机未就绪不消费。
- 资格持久化失败不调用相机。
- 核销成功后捕获失败仍消费。
- 核销成功后模拟崩溃，重启转为 `failedConsumed`。
- 保存失败仍消费。
- 删除照片不恢复资格。
- 23:59 核销、00:00 保存仍归属前一天。
- 前一天待显影不影响第二天拍摄。
- 显影时间到达后的前台恢复。
- 月末、年末、闰年和时区切换。
- 重复执行恢复流程结果不变。

## 16. 验收标准

- 工程中不存在绕过 ShutterGate 的相机捕获入口。
- 每个日期至多出现一个成功捕获令牌。
- 捕获前核销顺序有自动化测试证明。
- 所有核销后失败均保持资格已消费。
- 删除作品不会删除快门消费事实。
- 模拟器完成状态机、并发和恢复测试。
- 真实 iPhone 完成连续点击、后台切换和捕获失败场景验证。

## 17. Debug 本机调试例外

仅 Debug 构建可通过五个指定历史日期的十次点击进入调试菜单。用户明确确认「重置今日快门与作品」后，调试工具删除今日快门记录与作品；Release 不编译该入口。正在 `capturing` 或 `processing` 的记录不能重置，以免与尚未结束的捕获和保存流程交错。重置后相机缓存状态失效，下一次进入相机时重新读取今日资格并准备会话。此例外不改变正式产品中“捕获开始后资格不可恢复”的规则。

## 18. 季节显影快照与恢复语义

- 季节显影上下文（拍摄时刻温度、温度来源 `actual`/`simulated`、显影模式、`DevelopmentSeed` 与解析后的渲染参数）在快门捕获后原子冻结写入作品持久化元数据（iOS `ImageAdjustments.developmentSnapshot` / Android `MomentMetadata.developmentSnapshot`）。
- 延迟显影在当日稍晚解锁时严格使用拍摄时刻冻结的 `DevelopmentSnapshot`，不得重新采样夜晚温度或生成新的随机种子。
- 渲染或保存失败不恢复快门资格；若通过已有调试彩蛋合法重置并重新拍摄，新作品将生成独立的显影快照。
