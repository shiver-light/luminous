# 灵光摄影 Luminous — 双人快门状态同步与共同显影规范

## 1. 状态权威来源

- **本人每日快门资格**：由本地 `ShutterGate`、持久化快门消费记录、本地 `Artwork` 与显式待同步操作队列（`TogetherPendingOp`）共同决定；任何网络失败或服务端旧响应均不得恢复已消费快门。
- **Partner 快门与照片状态**：以服务端 `TogetherSessionPayload`（含 `myStatus`、`partnerStatus`、`revealStatus`）及已授权的 `SharedPhotoPayload` 为准。
- **共同显影权限**：严格以服务端计算的 `finalRevealAt = max(userA.RevealAt, userB.RevealAt)` 为准，必须同时满足双方均已有效拍摄、双方均已上传有效照片、会话未过期且 `now >= finalRevealAt`。

## 2. 统一参与者进度状态

双端通过 `TogetherProgressResolver` 将快门消费、照片上传与显影时间分离解析：

| 状态 | 含义 | 首页图形 |
|---|---|---|
| `available` | 尚未拍摄 | 空心圆（`○`） |
| `captured` / `syncing` | 已拍摄，快门上报或照片上传中 | 半实心圆（`◐`） |
| `uploaded` / `developing` | 已确认上传 / 等待共同显影 | 实心圆（`●`） |
| `revealed` | 已共同显影并授权展示 | 9×9 CHROMA 真实色块（`■`） |
| `withdrawPending` | 用户主动撤回，等待同步至服务端 | 空心圆（`○`） |
| `unknown` | 当前无法确认最新状态 | 低对比度虚线圆（`◌`） |
| `unavailable` / `failed` | 不可用或异常 | 带横线圆环 |

## 3. 显式待同步操作与幂等安全

- 正常拍摄与主动撤回分别持久化为独立的 `TogetherPendingOp`（`operationType = shoot | resetShutter`），包含 `operationId`、`pairingId`、`sessionId`、`userId`、`dayKey`、`expectedRevision`。
- **严禁**从普通拍摄记录或 `shutterSyncRecord.sessionId` 推断撤回任务；仅当存在显式 `resetShutter` 操作时才允许调用 `POST /api/v1/sessions/{id}/together-reset-shutter`。
- 服务端 `shootTogetherDB` 支持 `operationId` 幂等重放；`resetTogetherShutterDB` 支持幂等空撤回（不重复递增 `revision`）及 `expectedRevision` 防过期撤回保护（`409 stale_reset_request`）。

## 4. 共同显影权限与离线补传

- 服务端 `ApplyMutualRevealStatus`（`ListSessionPhotos`、`GetPhotoForUser`、`DownloadPhoto`）统一拦截未达到共同显影条件的 Partner 照片，返回 `409 developing_not_ready` 并隐藏 `renderMeta`、`encryptionNonce` 与 `contentSha256`。
- 上传接口支持 `X-Reveal-At` / `X-Captured-At`（服务端校验在合理时间窗内），离线补传不偏移原定显影时间。

## 5. 自适应轮询与网络恢复

- 双端均由 `TogetherCoordinator.refreshTogetherProgress()` 统一调度，使用单飞合并（iOS `inFlightProgressTask` / Android `progressMutex`），仅在 `revision`、`photoUploaded` 或 `revealStatus.ready` 变化时触发完整照片下载与合成。
- 轮询策略：未锁定主题 `4s`；双方未拍 `15s`；单方已拍 `8s`；双方已拍等待上传 `10s`；已完成 `60s`/低频；网络异常指数退避 `10s → 20s → 40s → 60s → 120s`，网络恢复（`NWPathMonitor` / `ConnectivityManager.NetworkCallback`）后立即重试。
