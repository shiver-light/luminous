# Luminous — BETWEEN US 统一单双人摄影规则（最新权威规范）

> 一个人，记录世界。两个人，各自记录世界的一半。

## 1. 统一四维摄影模型
- **CaptureScope**：`personal`（个人） / `together`（彼此）
- **CaptureFormat**：`single`（单幅 / 同题） / `halfFrame`（半格） / `doubleExposure`（双曝）
- **InspirationMode**：`chooseOneOfThree`（三选一，双人默认） / `random`（每日随机） / `free`（无主题）
- **CaptureSchedule**：`sameDay`（同日，默认） / `acrossDays`（跨日，仅半格与双曝开放）

## 2. 核心简化原则
1. **一次绑定，长期有效**：绑定一次后即拥有长期共同摄影空间，无需每日重新邀请、重新确认、投票、为你选题或设置摄影频率。
2. **先确认，先生效（First-Confirm-Wins）**：三选一模式下双方看到完全相同的三个候选；任一方率先确认即原子锁定当日共同主题，另一方自动同步并提示「今天的灵感已经选好了」。
3. **统一主题分配（`PromptAssignmentResolver`）**：
   - 普通主题 / 单色 / 偶然的散步：双方相同命题。
   - 双色（`colorPair`）：双方看到完整双色并分别突出本人负责的颜色。
   - 双主题（`paired`）：角色 01 拍 `firstPrompt`，角色 02 拍 `secondPrompt`。
   - 角色仅在双联/双曝作品成功完成后自动轮换一次（`A ↔ B`）。
4. **统一快门与共同显影**：
   - 个人与双人共用本地 `ShutterGate`，核销持久化成功后才调用相机。
   - `finalRevealAt = max(participantA.personalRevealAt, participantB.personalRevealAt)`，未达揭晓时间前双方互相不可见对方照片与 CHROMA。
