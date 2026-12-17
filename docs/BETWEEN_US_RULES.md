# Luminous — BETWEEN US 统一单双人摄影规则（最新权威规范）

> 每天一个命题，一次快门。有时，是两个人的目光。

## 1. 单一每日摄影上下文（无首页个人/彼此切换）
- **未绑定**：自动使用个人摄影上下文（`personal`），保留原有单幅与个人跨日（半格 / 双曝）体验。
- **已绑定且生效**：自动使用共同摄影上下文（`together`），首页直接呈现共同主题与极简双圆点状态标识（`○ ○` / `● ○` / `○ ●` / `● ●` / `◉ ◉`），不再在首页展示个人/彼此切换 Tab。
- **优先级**：已拍摄作品快照 (`CaptureContextSnapshot`) > 当日已冻结上下文 > 尚未完成的个人跨日作品 > 当日有效绑定关系 > 默认个人规则。

## 2. 统一主题库与严格拆分规则
- **单一数据源（SSOT）**：服务端通过 `scripts/sync_shared.py --platform all` 同步并内嵌 `shared/inspiration/prompts.json`（980 条）、`weights.json`（含 3% 特殊灵光）、`half_frame.json` 与 `double_exposure.json`，不再使用硬编码 `defaultSharedCatalog`。
- **严格拆分（`PromptAssignmentResolver`）**：
  - 仅当主题具备明确 `colorPair`（双 HEX 颜色）或双子主题（`firstPrompt` 与 `secondPrompt` 均非空）时才拆分角色 01 / 02。
  - 严禁根据标题是否包含「与」「和」「&」做字符串猜测拆分。
  - 双方始终看到完整主题标题与固定左右顺序，仅高亮本人负责的部分。

## 3. 统一灵感方式与摄影形式
- **灵感方式**：复用 `chooseOneOfThree`（默认，First-Confirm-Wins 原子锁题）、`random`（服务端自动锁定）、`free`（无题自由拍摄）。
- **摄影形式**：`single`（单幅）、`halfFrame`（半格）、`doubleExposure`（双曝）。双人模式默认**同日完成**（移除首页与形式弹窗中的同日/跨日切换）；个人原有跨日规则完整保留。
- **偏好与角色轮换**：双人偏好与 `nextRoleTurn` 持久化于 PostgreSQL `together_preferences`；对当日已有会话的修改默认次日生效；角色仅在需要分工的共同作品首次完成时原子轮换一次（`roleRotated` 防重）。

## 4. 唯一快门与不可变作品快照
- **唯一快门**：`ShutterGate` 按当前上下文校验（`together` 模式校验共同会话是否确认与本人拍摄资格，不与个人 `DailyPrompt` 冲突）。
- **不可变快照（`CaptureContextSnapshot`）**：按下快门前冻结上下文并随 `Artwork` 永久保存（SwiftData `captureContextData` / Room `captureContextJson`）。首页拍后展示、时光日历、作品详情与瞬间档案优先读取作品自身快照，历史作品不受实时 `TogetherCoordinator` 或解绑/重绑影响。
- **后台同步与隐私**：本地保存与后台加密上传解耦；`PhotoSyncQueue` 按任务绑定 `pairingId` 与对应会话密钥，解绑即清理旧会话与缓存；未达 `finalRevealAt = max(A.personalRevealAt, B.personalRevealAt)` 前双方互相不可见对方照片。

## 5. 主题与 Capture Format 联动原子锁定
- **确认前**：`draftCaptureFormat` 为本地预选状态，双方可各自自由切换 `single` / `halfFrame` / `doubleExposure`，不互相覆盖、不重新抽题、不污染个人摄影偏好。
- **三选一确认**：`POST /api/v1/sessions/:id/confirm` 在同一个数据库事务中同时原子锁定 `promptLocked = true` 与 `captureFormatLocked = true`（First-Confirm-Wins），后到请求直接收敛返回先确认方的 `(selectedPrompt, confirmedCaptureFormat)`。
- **每日随机 / 无主题**：主题可提前确定（`promptLocked = true`），`captureFormatLocked` 保持 `false` 直到第一位拍摄者按下快门前完成服务端锁定；若此时离线或锁定失败，不消耗快门。
- **锁定后与次日解锁**：锁定后当日双方禁止修改摄影形式，UI 显示轻量锁图标；进入下一摄影日创建新会话时自动解除锁定。

## 6. 双人三选一候选生成策略
- **服务端统一生成与持久化**：`chooseOneOfThree` 候选列表与顺序统一由 Go 服务端 `selectThreeChoiceCandidates` 生成并持久化于数据库，双端直接展示，不二次过滤或重排。
- **特殊主题上限与概率**：需要双方拆分拍摄的特殊主题（`colorPair`、`firstPrompt + secondPrompt`、`halfFrame`/`doubleExposure` 专属双主题）每组最多 1 个；60% 概率为「2 个普通主题 + 1 个特殊主题」，40% 概率为「3 个普通主题」，特殊主题位置随机洗牌（不通过标题字符猜测拆分）。
- **多样性约束**：颜色类主题（单色 + 双色）合计最多 1 个、「偶然的散步」最多 1 个、3 个主题 ID 互不重复，普通主题优先取自不同分类；候选不足时优先放宽普通分类多样性以保证生成稳定且不突破特殊主题上限。

