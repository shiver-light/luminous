# 灵光摄影 Luminous — Partner 系统推送架构与接入规范（第二阶段）

## 1. 总体架构

- **iOS**：Apple 原生 APNs（HTTP/2 Provider API + `.p8` ES256 JWT）。不使用极光 iOS SDK。
- **Android**：极光推送 JPush 官方 SDK（`cn.jiguang.sdk:jpush:5.9.2`），定向 `registration_id` 推送。不接入 FCM、统计或广告模块。
- **Go Server**：统一通过 `push.Service` + PostgreSQL 持久化 `push_outbox` 表 + 后台 `push.Worker` 异步分发与重试。不引入 Redis、Kafka 或 WebSocket。

## 2. 统一 Partner 事件模型

服务端在业务成功提交后生成 `PartnerPushEvent`（`eventId`, `eventType`, `pairingId`, `sessionId`, `revision`, `dayKey`, `occurredAt`, `deepLink`, `title`, `body`）：

| `eventType` | 触发条件 | 通知正文（标题统一为「灵光摄影」） |
|---|---|---|
| `pairing_established` | 对方加入邀请 | 你们开始共同记录时间了。 |
| `pairing_dissolved` | 对方解除关系 | 共同摄影已结束。 |
| `prompt_selected` | 对方首次确认共同主题 | 对方选择了「{主题名称}」。 |
| `prompt_reset` | 对方重置共同主题 | 今天的灵感可以重新选择了。 |
| `partner_captured` | 对方完成今日拍摄 | 对方完成了今天的拍摄。 |
| `partner_shutter_reset` | 对方重置今日快门 | 对方重新获得了今天的快门。 |
| `artwork_ready` | 双方完成且到达共同显影时间 | 今天的两张照片，相遇了。 |
| `half_frame_ready` | 半格双方完成且可显影 | 你们的半格照片已显影。 |
| `double_exposure_ready` | 双重曝光双方完成且可显影 | 两束光，终于重叠。 |
| `reply_received` | 收到摄影回信 | 收到一封新的摄影回信。 |

## 3. 安全与防重机制

- **隐私与最小载荷**：推送 Payload 仅携带事件标识、会话/日期索引与 `deepLink`，禁止包含照片内容、下载 URL、加密密钥、位置或个人邮箱。
- **解除关系清理**：`pairing_dissolved` 入队前自动取消旧 `pairingId` 下尚未发送的普通通知，保留解除通知本身。
- **过期与幂等**：`push_outbox` 对 `(event_id, device_id)` 建立唯一索引；Worker 发送前校验 `pairing` 活跃状态及 `shared_sessions.revision` 是否已过期。
- **前台与轮询去重**：
  - iOS 前台 `willPresent` 触发刷新并拦截系统通知横幅（返回 `[]`），避免与第一阶段 `GlobalPartnerBannerOverlay` 重复。
  - Android 前台收到 `onNotifyMessageArrived` 时清除系统通知栏提示并触发刷新，由根级 `GlobalPartnerBannerOverlay` 展示。
  - 双端 `PushNotificationManager` 持久化最近 100 条 `eventId`，并与 `PartnerEventTracker` 共享去重。
- **Android 厂商通道说明**：当前基础版已接入极光自有通道；若荣耀/华为/小米/OPPO/vivo 设备进程被系统清理，需在对应厂商开放平台完成应用注册与签名认证并配置极光厂商插件，方可实现系统级离线唤醒。
