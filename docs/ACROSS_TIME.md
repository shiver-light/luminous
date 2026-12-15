# Luminous Across Time（跨日摄影）规范

> 一天只有一次快门，但一张照片可以拥有不止一天的时间。

## 1. 支持的拍摄方式（CaptureFormat）

| `CaptureFormat` | 中文 | 英文 | 说明 |
|---|---|---|---|
| `single` | 单幅 | `SINGLE` | 默认模式，一天一张照片，一日一作品 |
| `halfFrame` | 半格 | `HALF FRAME` | 跨日半格双联：Day 1 左格 `01A`（3:4），Day 2 右格 `01B`（3:4），合成为 3:2 经典胶片画幅（`#171816`） |
| `doubleExposure` | 双曝 | `DOUBLE EXPOSURE` | 跨日双重曝光：Day 1 第一重底片，Day 2 实时预览辅助 + GPU `-0.45/-0.55 EV` 线性曝光混合 |

## 2. 跨日状态机（AcrossTimeWorkState）

- `draft` -> `capturingFirst` -> `waitingForSecond` -> `readyForSecond` -> `capturingSecond` -> `compositing` -> `completed`
- 终止/异常状态：`finalizedAsSingle`（用户主动结束未完成作品，将第一格保留为单幅作品）、`recoverableError`
- 时间锁定规则：
  - 第一次拍摄后锁定 `CaptureFormat`、相纸/胶片选择与完整双联命题。
  - `earliestSecondCaptureDate = nextDayKey(firstCaptureDate)`。
  - 若设备时钟回拨或仍停留在 `firstCaptureDate` 当天，`effectiveState` 保持 `waitingForSecond`，不允许在同一自然日连续完成两次曝光。
  - 错过日期自动顺延：只要 `todayKey > firstCaptureDate && todayKey >= earliestSecondCaptureDate`，即进入 `readyForSecond`。

## 3. 跨平台命题与配置文件（SSOT）

- 配置文件：`shared/config/across_time.json`
- 半格命题库：`shared/inspiration/themes/half_frame.json`（100 组双联命题）
- 双曝命题库：`shared/inspiration/themes/double_exposure.json`（100 组双联命题）
- 同步校验：`python3 scripts/sync_shared.py --platform all` 与 `python3 scripts/sync_shared.py --check`

## 4. 延迟显影与季节显影联动

- **延迟显影**：最终作品揭晓时间 `finalRevealAt = max(firstCapture.revealAt, secondCapture.revealAt)`。在任一底片到达显影时间前，不暴露未显影照片内容；双曝模式在 Day 2 取景器中仅当 Day 1 已显影时才允许开启 `Ghost / Live` 参考叠加。
- **季节显影**：
  - 半格模式：左半格与右半格各自按拍摄当天的温度快照独立显影，左右可呈现不同季节色彩。
  - 双曝模式：先在纯净线性空间完成双底片混合，再统一经过一次胶片、季节显影与相纸管线。

## 5. 日历、瞬间档案与「时间的例外」彩蛋兼容

- **日历**：`firstCaptureDate` 与 `secondCaptureDate` 均通过 `workID` 关联同一跨日作品；未完成作品在 Day 1 单元格显示金色状态点。
- **瞬间档案**：保留 `01` / `02` 两次真实拍摄记录（日期、子命题、真实温度快照等），不伪造缺失字段。
- **导出命名**：`Luminous_HalfFrame_YYYYMMDD_YYYYMMDD.jpg` / `Luminous_DoubleExposure_YYYYMMDD_YYYYMMDD.jpg`。
- **时间的例外彩蛋**：
  - 重置 Day 1：清除未完成的跨日作品。
  - 重置 Day 2：将已完成作品回退至 `readyForSecond`，保留 Day 1 原片与元数据。
