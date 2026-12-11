# 灵光摄影 Luminous

> 每天一个命题，一次快门，一首无字的诗。

Luminous（灵光摄影）是一款限制型日常摄影 App：每天获得一个摄影命题，每个自然日只有一次有效快门机会，作品最终进入个人摄影日历。

本仓库采用 **iOS / Android 双平台 Monorepo** 结构：两个平台分别使用原生技术栈独立构建与发布，并共享同一套产品规范、设计 Token、灵感库、胶片模拟参数、相纸模板、数据结构规范与跨平台测试向量。

## 仓库目录结构

```text
Luminous/
├── AGENTS.md                 # 根目录跨平台开发与协作规范
├── README.md
├── .gitignore
├── ios/                      # iOS 原生工程（Swift / SwiftUI）
│   ├── AGENTS.md
│   ├── Luminous.xcodeproj/
│   ├── Luminous/
│   ├── LuminousTests/
│   └── LuminousUITests/
├── android/                  # Android 原生工程预留（Kotlin / Jetpack Compose）
│   ├── AGENTS.md
│   └── README.md
├── shared/                   # 跨平台公共资源唯一数据源
│   ├── AGENTS.md
│   ├── manifest.json         # 公共资源版本与 SHA-256 校验清单
│   ├── inspiration/          # 880 个摄影命题、分类权重与主题配置
│   ├── film/                 # Polaroid Classics 胶片参数与管线定义
│   ├── paper/                # 相纸模板尺寸、有效成像区域与纹理配置
│   ├── design/               # 语义颜色、字体与间距 Token
│   ├── schemas/              # 跨平台数据契约（JSON Schema）
│   ├── testdata/             # 快门状态机、日历与胶片跨平台测试向量
│   ├── localization/         # 公共文案预留
│   └── assets/               # 公共品牌资产预留
├── docs/                     # 产品规范与平台架构文档
│   ├── PRD.md
│   ├── SHUTTER_STATE_MACHINE.md
│   ├── UI.md
│   ├── CAMERA_SYSTEM.md
│   ├── MOMENT_ARCHIVE.md
│   ├── ARCHITECTURE.md
│   ├── ROADMAP.md
│   ├── ios/                  # iOS 真机验证与发布文档
│   └── android/              # Android 架构映射文档
└── scripts/                  # 命题构建与公共资源同步/校验脚本
```

## iOS 构建与测试

最低支持 **iOS 17.0**（Swift / SwiftUI / AVFoundation / Core Image / Metal / SwiftData）。

1. 用 Xcode 15.3+ 打开 `ios/Luminous.xcodeproj`，选择 `Luminous` scheme。
2. 命令行构建与测试：

```bash
xcodebuild -project ios/Luminous.xcodeproj -list
xcodebuild -project ios/Luminous.xcodeproj -scheme Luminous -destination 'generic/platform=iOS Simulator' build
xcodebuild -project ios/Luminous.xcodeproj -scheme Luminous -destination 'platform=iOS Simulator,id=<SIMULATOR_UDID>' test
```

> 真实相机、传感器与相册导出流程需连接真实 iPhone 验证，详见 `docs/ios/DEVICE_VALIDATION.md`。

## Android 开发规划

Android 端采用 **Kotlin + Jetpack Compose + CameraX/Camera2 + OpenGL ES + Room + DataStore + Gradle Kotlin DSL**。当前处于目录与架构预留阶段（尚未初始化 Gradle 工程与正式 `applicationId` / `minSdk` / `targetSdk`），详见 `android/README.md` 与 `docs/android/ARCHITECTURE.md`。

## 公共资源管理与同步

`shared/` 是两个平台公共资源的**唯一数据源（Single Source of Truth）**，禁止长期维护多份不同版本的静态配置。

- 重新编译 880 个灵感主题目录：`python3 scripts/build_themes.py`
- 同步公共资源至平台工程并更新 `shared/manifest.json`：

```bash
python3 scripts/sync_shared.py --platform all
```

- 校验平台资源是否与 `shared/` 保持一致（无漂移）：

```bash
python3 scripts/sync_shared.py --check
```

## 跨平台开发约定

- 修改 iOS 功能时，不顺便修改 Android；修改 Android 功能时，不顺便修改 iOS。
- 涉及 `shared/` 公共资源、Schema 或核心业务规则变更时，必须同步评估 iOS 与 Android 双平台影响。
- 产品规则优先级与各平台详细规范见根目录及各子目录的 `AGENTS.md`、`docs/PRD.md`、`docs/SHUTTER_STATE_MACHINE.md` 与 `docs/ARCHITECTURE.md`。
