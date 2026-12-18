# Luminous 双平台架构规范

## 1. 架构总览

Luminous 采用 **原生双端 + 公共契约与资源共享（Monorepo）** 架构：

- **iOS 端（`ios/`）**：Swift 5 / SwiftUI / AVFoundation / Core Image + Metal / SwiftData / FileManager。
- **Android 端（`android/`）**：Kotlin / Jetpack Compose / CameraX + Camera2 / OpenGL ES / Room + DataStore（当前为工程预留）。
- **公共层（`shared/`）**：作为静态配置、灵感目录、胶片参数、相纸模板、设计 Token、JSON Schema 与跨平台测试向量的唯一数据源（SSOT）。

不引入 Flutter、React Native、Kotlin Multiplatform 或 C++ 跨平台渲染引擎，确保两端各自发挥原生相机、GPU 渲染与系统存储的最佳可靠性。

## 2. 核心业务规则跨平台一致性

无论 iOS 还是 Android，以下核心规则必须 100% 一致（并由 `shared/testdata/` 验证）：

1. **每日唯一快门**：每个自然日（按用户当前本地时区 `YYYY-MM-DD` 计算）仅允许一次有效快门核销；`ShutterGate` 在真正触发相机捕获前原子持久化核销记录。
2. **失败与删除语义**：前置检查失败（无权限、相机未就绪）不消耗资格；一旦进入捕获流程，后续任何失败（编码、存储、崩溃）均保持已消耗状态；删除作品不恢复资格。
3. **每日命题**：每日命题在当日固定；自选模式仅在次日生效；3% 特殊灵光触发规则与分类权重一致（`shared/inspiration/weights.json`）。
4. **延迟显影**：昨日未显影作品不占用今日拍摄资格；待显影期间不暴露照片预览。
5. **非破坏性与原图保留**：永久保留原始照片，滤镜与画质调整以非破坏性参数存储，相纸与胶片渲染按 `shared/film/` 与 `shared/paper/` 管线执行。
6. **隐私与本地优先**：V1 无服务端、无账号体系、无第三方统计；位置、天气与 EXIF 隐私开关严格生效，分享导出剥离 GPS。

## 3. 公共资源同步与校验流

```text
shared/inspiration/themes/*.json
        │  (scripts/build_themes.py)
        ▼
shared/inspiration/prompts.json ──┐
shared/film/profiles/*.json     ──┼──► scripts/sync_shared.py ──► ios/Luminous/Resources/
shared/paper/templates.json     ──┤        (SHA-256 校验)        └► android/app/src/main/assets/shared/ (预留)
shared/design/*.json            ──┘
```

- `scripts/sync_shared.py --check` 用于在 CI 或构建阶段校验平台副本与 `shared/manifest.json` 的 SHA-256 一致性，仅在内容变更时写入目标文件，避免无意义的 Git diff。
- 当前 iOS 端已从 `shared/` 同步 `prompts.json` 与 `Profiles/*.json`；设计 Token（`EditorialDesignSystem.swift`）与相纸常量（`FilmProfile.swift`）已镜像至 `shared/` 供跨平台对齐，后续可按需接入构建期代码生成或读取。

## 4. 目录职责边界

- `docs/` 根目录：跨平台产品、状态机、相机、瞬间档案与架构文档。
- `docs/ios/`：iOS 专属真机验证清单与 App Store / TestFlight 发布文档。
- `docs/android/`：Android 技术选型与模块映射文档。

## 5. 双人摄影跨平台契约与渲染管线

- **统一模式解析**：`TogetherCaptureMode.parse` / `resolve` 将 `"single"` 与历史 `"samePrompt"` 映射为单幅模式，`"halfFrame"` 与 `"doubleExposure"` 映射为合成模式。
- **渲染元数据兼容**：`FilmProfileCatalog.canonicalFilmId` 与 `TogetherPhotoRenderMeta.canonicalFilmId` 统一客户端预设标识至 `shared/film/presets.json` 标准 ID；`renderSeed` 新生成严格限制在 `1...Int64.max` 并容错解析历史 `UInt64` 数值；服务端 `X-Render-Meta` 上限为 `8192` 字节。
- **上传压缩与一致合成**：`SharedPhotoUploadProcessor` 按拍摄形式执行等比缩边（单幅/双曝 `2880px`、半格 `2560px`）与自适应 JPEG 压缩；`halfFrame` / `doubleExposure` 均使用双方 `my_shared_upload.jpg`（`A_shared`）+ `partnerBytes`（`B_shared`）作为合成输入，并通过 `PartnerRenderCacheKey`（`sessionId`, `photoId`, `contentSha256`, `renderMetaHash`, `filmProfileVersion`, `paperTemplateVersion`, `renderAlgorithmVersion`）驱动后台重新渲染。
