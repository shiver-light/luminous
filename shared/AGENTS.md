# Luminous Shared 公共资源规范

本规范适用于 `shared/` 目录。`shared/` 是 iOS 与 Android 双平台公共资源的唯一数据源（Single Source of Truth）。

## 1. 目录与资源格式

- `inspiration/`：`themes/*.json`（源分类）、`prompts.json`（编译后 880 主题目录）、`weights.json`（分类权重与 3% 特殊灵光配置）。
- `film/`：`presets.json`（预设索引与 10 阶段管线顺序）、`profiles/*.json`（Polaroid Classics 参数）、`luts/`（`.cube` 3D LUT 预留）。
- `paper/`：`templates.json`（相纸尺寸、有效成像区域、边距与纹理参数，统一使用 `px` 与左上角原点定义）、`textures/`（纹理资产预留）。
- `design/`：`colors.json`、`typography.json`、`spacing.json`、`tokens.json`。
- `schemas/`：跨平台数据结构 JSON Schema（Draft 2020-12），统一字段语义、ISO-8601 时间格式、IANA 时区、角度/温度单位与可选字段。
- `testdata/`：跨平台行为测试向量（`shutter-cases.json`、`calendar-cases.json`）与胶片参考图预留（`film-reference/`）。
- `localization/` 与 `assets/`：跨平台公共文案与品牌资产预留。

## 2. 跨平台兼容性规则

- 严禁在 `shared/` 中存放平台专属 Swift 或 Kotlin 代码。
- 所有 JSON 资源与 Schema 必须包含版本号字段（如 `version` 或 `sharedVersion`）。
- 修改现有字段含义或枚举值属于破坏性变更，必须同步更新 `shared/schemas/` 并评估 iOS 与 Android 迁移影响。
- 不得在未验证成像一致性的情况下修改 `film/profiles/*.json` 或 `paper/templates.json` 的数值。

## 3. 资源同步与校验规则

- 修改 `inspiration/themes/*.json` 后，必须运行 `python3 scripts/build_themes.py` 重新生成 `shared/inspiration/prompts.json`。
- 修改 `shared/` 下任何受控 JSON 资源后，必须运行：

```bash
python3 scripts/sync_shared.py --platform all
python3 scripts/sync_shared.py --check
```

- `shared/manifest.json` 记录受控资源的 SHA-256 校验和与版本；`sync_shared.py` 仅在文件内容实际变化时写入平台目录，避免无意义的 Git diff。
- 平台目录中的同步副本为生成产物，禁止直接手工编辑平台副本。
