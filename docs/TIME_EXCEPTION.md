# 时间的例外（Time Exception）正式版彩蛋与相纸时间印记

## 1. Debug 与 Release 行为对照

| 能力 | Debug | Release |
| --- | --- | --- |
| 5 个固定特殊日期 + 本人生日 + Partner 共享生日 | 开启 | 开启 |
| 连续点击 10 次触发 + 音效 + 晃动 + 文案 | 保留 | 保留 |
| 重置今日快门 / 重抽今日灵感 | 无限次 | 每个有效月日每人每天 1 次 |
| 每日最大成功使用次数 | 无限制 | 最多 7 次（单人无生日 5、单人生日 6、双人双生日 7） |
| 使用记录持久化 | 不记录、不读取限制 | 持久化（按 `userId + dayKey + eggIds + dateKey`） |
| 相纸时间印记（Time Marks） | 隐藏 | 按当日成功次数显示（1–7 个微缩圆点） |
| 其他开发调试工具 | 保留 | 禁止开放 |

## 2. 彩蛋来源与稳定 ID 映射

- `egg_01` → `1991-11-01`
- `egg_02` → `2002-04-29`
- `egg_03` → `1966-06-09`
- `egg_04` → `1965-05-21`
- `egg_05` → `2023-11-05`
- `self_birthday` → 本人设置的有效生日（首次设置当日生效，修改或同日清空重设次日生效）
- `partner_birthday` → 当前有效绑定 Partner 主动开启 `shareBirthday` 的生日（解除绑定或关闭共享立即失效）

## 3. 日期重合与闰年规则

- 2 月 29 日在闰年匹配 `02-29`，非闰年映射至 `02-28`（不修改实际存储的生日）。
- 同一个有效月日重合时合并为一个入口，文案优先级：`sharedBirthday`（仅双方真实生日相同） > `selfBirthday` > `partnerBirthday` > `classic`。
- 合并入口成功使用一次仅增加 1 个时间印记，同时消费所有关联来源与 `dateKey`，清空生日不会恢复被合并的固定日期资格。

## 4. 事务性与持久化规则

- 策略封装：`TimeExceptionPolicy`（iOS `#if DEBUG`，Android `BuildConfig.DEBUG`）。
- 持久化：`TimeExceptionUsageStore`，按 `(userId, dayKey, eggIds, dateKey)` 与 `committedOperationIds` 记录。
- 事务流程：`beginUsage(...)` 预留 → 执行实际重置 → 成功 `commitUsage(operationId)`；失败或取消 `cancelUsage(operationId)`。
- 公共文案库：`shared/time_exception/quotes.json`（同步至 iOS `time_exception_quotes.json` 与 Android `assets/shared/time_exception/quotes.json`）。

## 5. 相纸时间印记（Time Marks）

- 组件：iOS `TimeMarksView` / Android `TimeMarks`。
- 位置：首页今日相纸 / 等待显影相纸底部右下角（距右边 `14 pt/dp`、距底边 `10 pt/dp`），仅作本地 UI Overlay 渲染。
- 视觉参数：圆点直径 `1.75 pt/dp`，间距 `3.5 pt/dp`（超过 5 个时微缩至 `2.5 pt/dp`），默认透明度 `25%`，使用主题/相纸 `ink` 色，右对齐从右向左增加 `1..7` 个圆点。
