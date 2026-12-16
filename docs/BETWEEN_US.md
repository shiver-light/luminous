# Luminous — BETWEEN US（彼此）双人摄影终端架构说明

> 今天，我们各自拍下世界的一半。

## 1. 核心原则
- **Local First**：未启用「彼此」的用户不创建匿名身份、不自动联网、不上传照片；即使服务器不可用，个人摄影（唯一快门、单幅/半格/双曝、CHROMA、日历、档案）完全正常运行。
- **每日唯一快门共享**：个人摄影与双人摄影共用每日唯一快门。已完成个人拍摄当天不可再拍双人，已完成双人拍摄不可通过切换 Format 或解除绑定重置快门。
- **匿名凭证安全存储**：iOS 使用 Keychain（`KeychainStore`），Android 使用 Android Keystore AES-256-GCM 封装（`KeystoreCredentialStorage`）。`IdentityManager` 使用单飞（single-flight）锁并发安全刷新 Token，网络瞬时异常不清除已有身份。

## 2. 服务端接口映射与已知限制
完整 API 对照与服务端待办清单见 [CLIENT_API_MAPPING.md](file:///Users/raymond/src/Luminous/docs/CLIENT_API_MAPPING.md)。

## 3. 核心模块
- **iOS**：
  - [IdentityManager.swift](file:///Users/raymond/src/Luminous/ios/Luminous/Services/Auth/IdentityManager.swift)
  - [TogetherModels.swift](file:///Users/raymond/src/Luminous/ios/Luminous/Services/Together/TogetherModels.swift)
  - [PhotoSyncQueue.swift](file:///Users/raymond/src/Luminous/ios/Luminous/Services/Together/PhotoSyncQueue.swift)
  - [TogetherCoordinator.swift](file:///Users/raymond/src/Luminous/ios/Luminous/Services/Together/TogetherCoordinator.swift)
  - [TwoHalvesRenderer.swift](file:///Users/raymond/src/Luminous/ios/Luminous/Services/Together/TwoHalvesRenderer.swift)
  - [BetweenUsComponents.swift](file:///Users/raymond/src/Luminous/ios/Luminous/Features/Together/BetweenUsComponents.swift)
  - [BetweenUsViews.swift](file:///Users/raymond/src/Luminous/ios/Luminous/Features/Together/BetweenUsViews.swift)
- **Android**：
  - [IdentityManager.kt](file:///Users/raymond/src/Luminous/android/app/src/main/kotlin/app/luminous/core/auth/IdentityManager.kt)（含 `KeystoreCredentialStorage`）
  - [TogetherModels.kt](file:///Users/raymond/src/Luminous/android/app/src/main/kotlin/app/luminous/core/together/TogetherModels.kt)
  - [PhotoSyncQueue.kt](file:///Users/raymond/src/Luminous/android/app/src/main/kotlin/app/luminous/core/together/PhotoSyncQueue.kt)
  - [TogetherCoordinator.kt](file:///Users/raymond/src/Luminous/android/app/src/main/kotlin/app/luminous/core/together/TogetherCoordinator.kt)
  - [TwoHalvesRenderer.kt](file:///Users/raymond/src/Luminous/android/app/src/main/kotlin/app/luminous/core/together/TwoHalvesRenderer.kt)
  - [BetweenUsComponents.kt](file:///Users/raymond/src/Luminous/android/app/src/main/kotlin/app/luminous/features/together/BetweenUsComponents.kt)
  - [BetweenUsScreens.kt](file:///Users/raymond/src/Luminous/android/app/src/main/kotlin/app/luminous/features/together/BetweenUsScreens.kt)

## 4. 当日加入、预约与双人选题规则
- **绑定即关系**：绑定不扣快门、不锁题；双方均未核销、无已确认个人命题、无个人跨日待完成作品时，当天即可开始，否则展示「明天开始」，资格未知显示「等待确认」。
- **共同日窗口**：按绑定双方确认的 IANA 时区计算左闭右开 `[startsAt, expiresAt)`（下一当地午夜，非固定 +24h），兼容夏令时与闰日。
- **四种选题方式**：`共同三选一`（默认；严格同题分歧由 `deciderTurn` 决定且仅在作品完成后轮换）、`共同随机`、`自由拍摄`、`为你选题`（仅双人半格开放，提交互换并显示 `From L.`/`From R.`；锁题前零泄露）。
- **防重抽与并发**：`together_daily_prompt_locks` 按 `(pairing_id, session_date)` 保留当日候选；`revision` 校验与事务锁行防止并发冲突。

## 5. 跨平台联调步骤（iPhone + Android）
1. 确保两端构建为 Debug 或 Staging（连接 `https://dev-api.shiverlight.date`），Release 构建仅连接 `https://api.shiverlight.date`。
2. 在设备 A 打开「设置 → 彼此 → 创建邀请」，生成 8 位邀请码与本地二维码。
3. 在设备 B 打开「设置 → 彼此 → 接受邀请」，扫描二维码或输入邀请码并确认绑定。
4. 在 Format Sheet 中切换至「彼此」，选择「共同命题」或「双人半格」，各自拍摄一次。
5. 双方完成拍摄且到达 `revealAt` 后，通过前台刷新查看共同显影作品与 `TIME BETWEEN` 瞬间档案。
