# 灵光摄影（Luminous）Monorepo 开发规范

## 1. 项目目标与仓库结构

灵光摄影是一款原生双平台限制型摄影 App：每天随机获得一个摄影命题，每个自然日只有一次有效快门机会，照片最终进入个人摄影日历。

产品口号：

> 每天一个命题，一次快门，一首无字的诗。

仓库采用单一 Git 仓库（Monorepo）管理 iOS、Android 与公共资源：

```text
Luminous/
├── AGENTS.md          # 根目录规范（本文件）
├── ios/               # iOS 原生工程（Swift / SwiftUI）
├── android/           # Android 原生工程（Kotlin / Jetpack Compose）
├── shared/            # 跨平台公共资源唯一数据源（SSOT）
├── docs/              # 产品、状态机、相机、架构与平台文档
└── scripts/           # 公共资源构建、同步与校验脚本
```

## 2. 规范阅读与优先级

开始开发前必须阅读：

- `docs/PRD.md`
- `docs/SHUTTER_STATE_MACHINE.md`
- `docs/UI.md`
- `docs/ARCHITECTURE.md`
- `docs/ROADMAP.md`
- 对应子目录的 `AGENTS.md`（`ios/AGENTS.md`、`android/AGENTS.md`、`shared/AGENTS.md`）

发生冲突时，规则优先级如下：

1. `docs/PRD.md` 中的明确产品规则。
2. `docs/SHUTTER_STATE_MACHINE.md` 中的快门一致性规则。
3. `docs/UI.md` 中的视觉和交互规则。
4. `docs/ARCHITECTURE.md` 与 `shared/schemas/` 中的跨平台契约。
5. 本文件及各平台 `AGENTS.md` 中的工程约束。

不得自行改变核心产品规则。发现冲突或无法验证的需求时，先记录问题并向用户说明。

## 3. 跨平台一致性要求

iOS 与 Android 各自使用原生技术栈独立构建和发布，但必须严格遵循同一套业务规则：

- **每日唯一快门**：每个自然日（本地时区 `YYYY-MM-DD`）仅允许一次有效快门核销；真实捕获前必须原子持久化核销记录。
- **失败与删除语义**：前置错误（权限拒绝、相机未就绪）不消耗资格；进入捕获流程后的任何失败仍消耗资格；删除照片不恢复资格；重启/崩溃不恢复资格。
- **延迟显影**：昨日未显影作品不占用今日拍摄资格；显影完成前不暴露照片内容。
- **每日命题**：当日命题稳定不变；自选模式次日生效；分类权重与 3% 特殊灵光以 `shared/inspiration/` 为准。
- **胶片与相纸**：使用 `shared/film/` 与 `shared/paper/` 定义的参数和渲染管线，保留原始照片，调整采用非破坏性参数。
- **瞬间档案与隐私**：V1 无服务端、无登录、无第三方统计；位置、天气与导出剥离 GPS 规则两端一致。

## 4. 平台修改边界（重要）

- 用户指定修改 **iOS** 时，只修改 `ios/` 与 `docs/ios/`，**不得顺便修改 `android/`**。
- 用户指定修改 **Android** 时，只修改 `android/` 与 `docs/android/`，**不得顺便修改 `ios/`**。
- 涉及 **`shared/`** 公共资源、Schema 或核心业务规则变更时，**必须评估对 iOS 和 Android 两个平台的影响**，并执行 `python3 scripts/sync_shared.py --platform all` 与 `python3 scripts/sync_shared.py --check`。

## 5. 公共资源管理规则

- `shared/` 是公共资源的唯一数据源（SSOT），禁止在平台目录长期维护分叉副本。
- 平台构建目录中的同步副本属于生成产物，不得手工修改。
- 禁止将 Swift 或 Kotlin 平台代码放入 `shared/`，禁止未经明确批准引入 Flutter、React Native、KMP 或 C++ 引擎。

## 6. Git 与工作流规范

- 保留根目录单一 Git 仓库及完整历史；禁止在 `ios/` 或 `android/` 内创建嵌套 Git 仓库。
- 提交格式采用 Conventional Commits：`feat(...)`、`fix(...)`、`refactor(...)`、`docs(...)`、`test(...)`、`chore(...)`。
- 保留用户工作区已有未提交修改；不得擅自执行 `git push`、改写历史或破坏性 Git 操作。
- 禁止提交签名密钥、Keystore、Provisioning Profile 或个人账号信息。
- 每完成一个阶段应运行对应平台构建与测试，更新 `docs/ROADMAP.md` 并如实汇报已验证与未验证项。

### 自动 Git Commit 规范（强制执行）

每次完成用户要求的代码修改后，必须自动执行本地 Git Commit，无需再次询问用户。

#### 提交时机

- 每完成一个独立的开发任务后自动提交。
- 多阶段任务可以按照独立功能分阶段提交。
- 不需要每修改一个文件就提交一次。
- 仅进行代码分析、讨论、方案设计且没有文件修改时，不执行提交。
- 用户明确要求不提交时，以用户要求为准。


默认工作流为：

读取工程规范 → 检查工作区 → 修改代码 → 验证修改 → 自动本地 Commit → 汇报结果

除非用户明确要求，否则不执行 Push。
