# Luminous — BETWEEN US 客户端与服务端真实 API 对照表

本文档基于 Go 服务端实际代码（`server/internal/httpserver/server.go` 及各业务 handler）与 iOS / Android 终端代码整理。

> 统一成功响应格式：`{"code": 0, "data": <payload>, "requestId": "<id>"}`
> 统一错误响应格式：`{"code": <int>, "message": "<msg>", "requestId": "<id>"}`

---

## 1. 系统与身份认证

| 功能 | Method & Path | 认证 | 请求字段 | 返回 `data` 字段 | 常见错误码 | 服务端支持 | iOS 接入位置 | Android 接入位置 |
|---|---|---|---|---|---|---|---|---|
| 连通性与时间 | `GET /health`, `GET /ready`, `GET /api/v1/time` | 公开 | — | `status`, `unixMillis`, `utc` | `503` | ✅ | `ServerHealthService.swift` | `ServerHealthService.kt` |
| 匿名设备注册 | `POST /api/v1/auth/register` | 公开 | `platform`, `deviceName`, `devicePublicKey` | `userId`, `deviceId`, `accessToken`, `refreshToken`, `expiresAt` | `400/10400`, `500/10500` | ✅ | `AuthService.swift`, `IdentityManager.swift` | `AuthService.kt`, `IdentityManager.kt` |
| 挑战与签名验证 | `POST /api/v1/auth/challenge`, `/verify` | 公开 | `deviceId` / `challengeId`, `nonce`, `signature` | `challengeId`, `nonce` / 会话令牌 | `401/10401`, `404/10404` | ✅ | `AuthService.swift` | `AuthService.kt` |
| 令牌刷新 | `POST /api/v1/auth/refresh` | 公开 | `refreshToken` | `userId`, `deviceId`, `accessToken`, `refreshToken`, `expiresAt` | `401/10401` | ✅ | `IdentityManager.swift` | `IdentityManager.kt` |
| 当前身份/登出 | `GET /api/v1/auth/me`, `POST /api/v1/auth/logout` | Bearer | — | `userId`, `deviceId`, `platform` / `revoked` | `401/10401` | ✅ | `AuthService.swift` | `AuthService.kt` |

---

## 2. 双人配对（Pairing）

| 功能 | Method & Path | 认证 | 请求字段 | 返回 `data` 字段 | 常见错误码 | 服务端支持 | iOS 接入位置 | Android 接入位置 |
|---|---|---|---|---|---|---|---|---|
| 查询绑定状态 | `GET /api/v1/pairing/status` | Bearer | — | `{status:"none"}` 或 `PairingObject` (`pairingId`, `status`, `inviteCode`, `qrPayload`, `partnerUserId`, `expiresAt`, `pairedAt`) | `401/10401`, `500/10500` | ✅ | `PairingService.swift`, `TogetherCoordinator.swift` | `PairingService.kt`, `TogetherCoordinator.kt` |
| 创建邀请码 | `POST /api/v1/pairing/invite` | Bearer | — | `PairingObject` (`status:"pending"`, `qrPayload:"luminous://pair?code=..."`) | `409/10409 already_paired` | ✅ | `PairingService.swift`, `CreateInvitationView.swift` | `PairingService.kt`, `BetweenUsScreens.kt` |
| 接受邀请绑定 | `POST /api/v1/pairing/join` | Bearer | `inviteCode` | `PairingObject` (`status:"active"`, `pairedAt`) | `400/10400 cannot_join_own_invite`, `404/10404`, `409/10409` | ✅（即时生效） | `PairingService.swift`, `AcceptInvitationView.swift` | `PairingService.kt`, `BetweenUsScreens.kt` |
| 解除绑定 | `POST /api/v1/pairing/dissolve` | Bearer | — | `PairingObject` (`status:"dissolved"`) | `404/10404 no_active_pairing` | ✅ | `PairingService.swift`, `PartnerDetailView.swift` | `PairingService.kt`, `BetweenUsScreens.kt` |

---

## 3. 共同摄影会话（Sessions）

| 功能 | Method & Path | 认证 | 请求字段 | 返回 `data` 字段 | 常见错误码 | 服务端支持 | iOS 接入位置 | Android 接入位置 |
|---|---|---|---|---|---|---|---|---|
| 获取当前会话 | `GET /api/v1/sessions/current?date=YYYY-MM-DD` | Bearer | Query `date` (可选) | `null` 或 `SessionObject` (`sessionId`, `pairingId`, `sessionDate`, `initiatorUserId`, `sharedSeed`, `promptId`, `promptTitle`, `promptType`, `captureFormat`, `status`, `userAShotAt`, `userBShotAt`, `expiresAt`, `completedAt`) | `400/10400`, `409/10409 no_active_pairing` | ✅ | `SharedSessionService.swift`, `TogetherCoordinator.swift` | `SharedSessionService.kt`, `TogetherCoordinator.kt` |
| 发起共同会话 | `POST /api/v1/sessions` | Bearer | `sessionDate`, `timezone`, `promptId`, `promptTitle`, `promptType`, `captureFormat` (`single`\|`halfFrame`\|`doubleExposure`), `sharedSeed` | `SessionObject` (`status:"waiting_partner"`) | `400/10400`, `409/10409 session_already_exists` | ✅ | `SharedSessionService.swift` | `SharedSessionService.kt` |
| 加入共同会话 | `POST /api/v1/sessions/:id/join` | Bearer | `timezone` | `SessionObject` (`status:"ready"`) | `404/10404`, `409/10409 session_expired` | ✅ | `SharedSessionService.swift` | `SharedSessionService.kt` |
| 提交快门记录 | `POST /api/v1/sessions/:id/shoot` | Bearer | `localDate` (`YYYY-MM-DD`) | `SessionObject` (`status:"in_progress"\|"completed"`) | `409/10409` | ✅ | `SharedSessionService.swift`, `CameraViewModel.swift` | `SharedSessionService.kt`, `CameraViewModel.kt` |

---

## 4. 照片同步、共同影集与推送

| 功能 | Method & Path | 认证 | 请求/Header | 返回 `data` | 常见错误码 | 服务端支持 | iOS 接入位置 | Android 接入位置 |
|---|---|---|---|---|---|---|---|---|
| 申请上传凭证 | `POST /api/v1/photos/upload-ticket` | Bearer | `{sessionId}` | `ticketId`, `storageKey`, `maxBytes`, `uploadPath`, `expiresAt` | `404/10404` | ✅ | `PhotoSyncService.swift`, `PhotoSyncQueue.swift` | `PhotoSyncService.kt`, `PhotoSyncQueue.kt` |
| 上传照片二进制 | `PUT /api/v1/photos/upload/:ticketId` | Bearer | Headers: `X-Idempotency-Key`, `X-Content-SHA256`, `X-Encryption-Nonce`, `X-Encryption-Alg`, `X-Half-Frame-Slot`, `X-Reveal-Delay-Seconds` | `PhotoObject` (`photoId`, `status`, `downloadAllowed`, `revealAt`, `halfFrameSlot`) | `400/10400`, `409/10409`, `413/10413` | ✅ | `PhotoSyncService.swift`, `PhotoSyncQueue.swift` | `PhotoSyncService.kt`, `PhotoSyncQueue.kt` |
| 查询会话照片 | `GET /api/v1/sessions/:id/photos` | Bearer | — | `[]PhotoObject` | `404/10404` | ✅ | `PhotoSyncService.swift` | `PhotoSyncService.kt` |
| 下载照片二进制 | `GET /api/v1/photos/:id/download` | Bearer | — | `application/octet-stream` + `X-Content-SHA256`, `X-Encryption-Alg`, `X-Encryption-Nonce` | `409/10409 developing_not_ready`, `410/10410` | ✅ | `PhotoSyncService.swift` | `PhotoSyncService.kt` |
| 保存/同步共同作品 | `POST /api/v1/album/artworks`, `GET /api/v1/album/sync` | Bearer | `sessionId`, `title`, `captureFormat`, `filmStockId`, `chromaHex`, `leftPhotoId`, `rightPhotoId`, `artworkDate` | `ArtworkObject` / `AlbumSyncPage` | `400/10400`, `404/10404`, `409/10409` | ✅（元数据） | `SharedAlbumService.swift` | `SharedAlbumService.kt` |
| 注册/注销推送 | `POST /api/v1/push/register-token`, `DELETE /api/v1/push/token` | Bearer | `platform`, `provider`, `pushToken`, `environment` | `enabled`, `deviceId`, `platform` | `400/10400` | ✅（后端为 `NoopDispatcher`） | `SharedAlbumService.swift`, `TogetherNotificationService.swift` | `SharedAlbumService.kt`, `TogetherNotificationService.kt` |

---

## 5. 服务端待办清单（当前协议缺失项，客户端不伪造）

1. **用户昵称与伙伴信息**：`users` / `pairing` 未提供昵称修改接口，也未在 `PairingObject` 返回伙伴显示名称或头像缩写；客户端暂用本地昵称 + 默认缩写（`L.` / `R.`）展示。
2. **两步配对确认**：`POST /api/v1/pairing/join` 直接激活关系；客户端在发起 `join` 前提供明确二次确认弹窗。
3. **E2EE 密钥交换协议**：服务端尚未提供双人公钥交换或共享密钥指纹接口；客户端不在隐私文案中宣称已完成端到端加密，明确说明为 HTTPS 传输加密与服务端受控隔离存储。
4. **服务端可选共享隐私字段**：`shared_photos` / `shared_artworks` 暂无城市、天气、温度、方向、姿态字段；客户端上传共享副本时默认剥离 GPS 与敏感 EXIF，仅保留必需字段。
5. **服务端显影门禁与作品删除**：`UploadEncryptedPhoto` 默认立即可下载（除非传 `X-Reveal-Delay-Seconds`）且未强制双方均完成才揭晓；客户端在 UI 层叠加“双方完成且到达约定显影时间后才揭晓”的共同显影校验，并在彩蛋/删除流程中禁止绕过或撤销已共享作品。
6. **APNs / FCM 实际推送投递**：服务端当前注入 `push.NoopDispatcher{}`；客户端在启用提醒时注册 Token，同时以前台主动刷新与本地显影通知兜底，不伪造远程推送成功。
