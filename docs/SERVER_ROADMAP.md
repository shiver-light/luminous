# Luminous Server Roadmap

> **原则**：核心摄影、每日快门、Across Time、CHROMA 与个人日历始终保持 **Local First**。所有 Phase 3+ 协作接口必须具备完整的设备身份与会话鉴权后才可开放，不得提前暴露未鉴权的业务接口。

## Phase 1：macOS 本地服务器（已完成）
- [x] Go 1.22 + Gin + PostgreSQL 17 + GORM + `golang-migrate` 服务端工程（`server/`）。
- [x] `GET /health`、`GET /ready`、`GET /api/v1/version`、`GET /api/v1/ping`、`GET /api/v1/time`、统一 JSON 错误、限流、请求体限制与优雅停机。
- [x] `LocalStorage`（防路径穿越与符号链接逃逸）与 `S3Storage` 扩展接口。
- [x] 多阶段 `Dockerfile`、`deploy/compose.yaml`、`deploy/compose.tunnel.yaml`（`secrets` 只读挂载 + `--protocol http2`）与 macOS 运维/备份脚本。
- [x] `shared/api/openapi.yaml` 接口契约。

## Phase 2：iOS 和 Android 网络基础层与服务器测试（代码已完成，待端到端实机联调）
- [x] iOS `APIConfiguration` / `APIClient` / `ServerHealthService` 与单元测试 `ServerNetworkTests`。
- [x] Android `ApiConfiguration` / `ApiClient` / `ServerHealthService` 与单元测试 `ServerNetworkTests`。
- [x] 仅 Debug 可见的「服务器连接」页面（Release 构建隐藏入口，不自动发起后台探测）。
- [ ] 在 iOS / Android 真机或模拟器中通过 `Staging`（`https://dev-api.shiverlight.date`）完成「测试连接」端到端验收。

## Phase 3：匿名设备身份与双人绑定（服务端与移动端基础层已完成）
- [x] 数据库迁移 `000002_phase3_identity_pairing`（`users`、`devices`、`auth_challenges`、`auth_sessions`、`pairings`）。
- [x] 服务端 `/api/v1/auth/*`（匿名注册、ECDSA P-256 质询签名验证、HMAC-SHA256 Access Token、Refresh Token 轮换与吊销）与 `/api/v1/pairing/*`（全部受 `RequireAuth` 保护：邀请码、`luminous://pair?code=...`、加入、状态查询、解除绑定）。
- [x] iOS（`KeychainStore` + `CryptoKit P256` + `AuthService` + `PairingService`）与 Android（`DeviceIdentityStore` `secp256r1` + `AuthService` + `PairingService`）客户端基础层及单元测试。
- [ ] 重建本地 Docker 容器应用 `000002` 迁移并完成双人绑定 UI 与公网联调验收。

## Phase 4：共同摄影会话（服务端与移动端基础层已完成）
- [x] 数据库迁移 `000003_phase4_shared_sessions`（`shared_sessions`，含唯一活跃会话约束与双人时间戳）。
- [x] 服务端 `/api/v1/sessions/*`（受 `RequireAuth` 保护：共同命题、64-bit 随机种子协商、`waiting_partner → ready → in_progress → completed / expired` 状态机、跨时区 ±1 天自然日校验）。
- [x] iOS（`SharedSessionService.swift`）与 Android（`SharedSessionService.kt`）共同摄影会话客户端服务及单元测试。
- [ ] 重建本地 Docker 容器应用 `000003` 迁移并接入共同摄影会话 UI。

## Phase 5：双人照片同步（服务端与移动端基础层已完成）
- [x] 数据库迁移 `000004_phase5_photo_sync`（`photo_upload_tickets`、`shared_photos`，含幂等键与 TTL 生命周期字段）。
- [x] 服务端 `/api/v1/photos/upload-ticket`、`PUT /api/v1/photos/upload/:ticketId`、`GET /api/v1/sessions/:id/photos`、`GET /api/v1/photos/:id/download`（全受 `RequireAuth` 与 `pairing` 成员隔离保护，校验 SHA-256、`developing` 共同显影时间锁与 `AES-256-GCM` 密文透传）。
- [x] iOS（`PhotoSyncService.swift`：`CryptoKit AES.GCM` + `SHA256` + 离线重试队列）与 Android（`PhotoSyncService.kt`：`AES/GCM/NoPadding` + `SHA-256` + 离线重试队列）及单元测试。
- [ ] 重建本地 Docker 容器应用 `000003`/`000004` 迁移并接入双人半格/共同显影 UI。

## Phase 6：双人影集（服务端与移动端基础层已完成）
- [x] 数据库迁移 `000005_phase6_shared_album`（`device_push_tokens`、`shared_artworks`、`photo_letters`）。
- [x] 服务端 `/api/v1/album/*`（共同作品聚合、`since` 游标跨设备增量同步、摄影回信）与 `/api/v1/push/*`（APNs / FCM 令牌注册与停用、`push.Dispatcher` 抽象）。
- [x] iOS（`SharedAlbumService.swift`）与 Android（`SharedAlbumService.kt`）双人影集、增量同步、推送令牌与摄影回信服务及单元测试。
- [ ] 重建本地 Docker 容器应用 `000005` 迁移、配置真实 APNs/FCM 凭证并接入双人影集 UI。

## Phase 7：扩展摄影玩法（已实现后端与双端服务及单测）
- 交换底片（Film Exchange）：`POST /api/v1/play/film-exchanges`、`POST /api/v1/play/film-exchanges/:id/accept`。
- 同一时刻（Same Moment）：`POST /api/v1/play/same-moments`、`POST /api/v1/play/same-moments/:id/respond`。
- 共享相纸盒（Shared Paper Box）：`POST /api/v1/play/paper-boxes`、`POST /api/v1/play/paper-boxes/:id/draw`（原子扣减 `remainingCount`）。
- 延迟来信（Delayed Letter）：`POST /api/v1/play/delayed-letters`、`GET /api/v1/play/delayed-letters`（收件人在 `deliverAt` 前返回 `sealed` 且隐藏正文）。

## Phase 8：正式生产部署（已实现编排、对象存储与运维脚本）
- Linux 云服务器（Ubuntu amd64 / arm64）生产编排：[compose.prod.yaml](file:///Users/raymond/src/Luminous/deploy/compose.prod.yaml)、[Caddyfile](file:///Users/raymond/src/Luminous/deploy/Caddyfile)（自动 HTTPS `https://api.shiverlight.date`）。
- 对象存储：无第三方 SDK 依赖的 AWS SigV4 [S3Storage](file:///Users/raymond/src/Luminous/server/internal/storage/s3.go)（兼容 R2 / S3 / MinIO，支持预签名 URL）。
- 自动化迁移、定时备份校验（`backup-verify.sh`）、生产预检（`prod-preflight.sh`）、`/metrics` 指标端点与 [PRODUCTION_DEPLOYMENT.md](file:///Users/raymond/src/Luminous/docs/PRODUCTION_DEPLOYMENT.md)。

## Phase 9：世界摄影
- 共同的天空（Shared Sky）、匿名颜色汇聚（CHROMA 匿名色彩流）。
- 匿名摄影展览。
- 内容审核、举报处理与严格隐私脱敏机制。
