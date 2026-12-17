# 灵光摄影 Luminous — Seasonal Development 季节显影系统

> 本文档中的温度响应参数、色偏曲线与缺陷概率均属于艺术化即时成像视觉模拟参数，不作为真实 Polaroid 相纸的实验室物理/化学标定数据。

## 1. 产品理念

季节显影（Seasonal Development）作为 Polaroid 宝丽来相纸的物理特性模拟层，在保留各款相纸原本色彩、反差、颗粒与白色边框的基础上，引入拍摄时的环境温度、季节与单张相纸微随机性，使不同季节拍摄的作品自然呈现差异：

- **冬季低温**：青绿色调、墨绿暗部、灰白高光、对比与饱和度轻微降低、颗粒与显影不均匀感增强。
- **夏季高温**：洋红/紫红偏移、淡粉高光、局部暖色泛红与轻微高光溢散。
- **适宜温度（18℃～25℃）**：保持相纸原本成像，不叠加季节偏移与随机缺陷。

## 2. 适用范围与显影模式

- **适用相纸**（来自 `shared/film/presets.json`）：
  - `polaroid_sx70`（Cold `1.20` / Heat `0.90` / Grain `1.10` / Unevenness `1.15`）
  - `polaroid_600`（Cold `1.00` / Heat `1.00` / Grain `1.00` / Unevenness `1.00`）
  - `polaroid_spectra`（Cold `1.10` / Heat `1.15` / Grain `1.05` / Unevenness `1.10`）
  - `polaroid_type669`（Cold `1.15` / Heat `1.05` / Grain `1.05` / Unevenness `1.20`）
- **不应用范围**：`original` 原画模式、相纸白色边框、日期文字与水印。
- **显影模式**：
  - `natural`（默认）：优先读取拍摄时刻有效气温（或近期缓存），无网络/无定位权限/无天气接口时自动无阻塞降级至离线季节模拟。
  - `seasonal`：纯离线根据当地月份、日期、时间、半球与每日稳定种子生成模拟温度。
  - `standard`：完全绕过季节显影处理，保留相纸默认成像。

## 3. 核心算法与跨平台一致性

跨平台统一配置位于 [seasonal_development.json](file:///Users/raymond/src/Luminous/shared/config/seasonal_development.json)，测试向量位于 [seasonal-development-cases.json](file:///Users/raymond/src/Luminous/shared/testdata/seasonal-development-cases.json)。

### 3.1 连续温度响应曲线
- `coldFactor = 1.0 - smoothstep(-10.0, 18.0, T)`
- `heatFactor = smoothstep(25.0, 42.0, T)`
- 温度缺失、`NaN`、`Infinity` 均安全拦截，不进入渲染管线。

### 3.2 亮度分区调色
- 标准化亮度：`luminance = 0.2126*R + 0.7152*G + 0.0722*B`
- `shadowWeight = 1.0 - smoothstep(0.15, 0.55, luminance)`
- `highlightWeight = smoothstep(0.55, 0.95, luminance)`
- `midtoneWeight = clamp(1.0 - shadowWeight - highlightWeight, 0.0, 1.0)`

### 3.3 确定性随机（SplitMix64）与缺陷规则
- 双平台采用同一 64 位 `SplitMix64` PRNG 与 FNV-1a 日期哈希种子。
- 每张照片在按下快门时生成一次 `developmentSeed` 并冻结 `DevelopmentSnapshot`。
- 极端温度缺陷采用连续概率曲线（13–30℃ 为 0%，-15℃ 上限 12%，45℃ 上限 15%），使用归一化边缘坐标，最大影响面积不超过 8%，最大叠加强度不超过 18%。

## 4. 图像渲染顺序
1. 原始图像读取与 EXIF/前置镜像校正
2. 曝光微调与相纸有效成像区裁剪
3. 镜头柔化与高光 Bloom（含季节调制）
4. 相纸色彩响应 / 3D LUT / 对比度与饱和度（含季节调制）
5. 5 点影调曲线
6. 季节显影阶段（亮度分区 RGB Gain、冷暖 Tint、黑位抬升、高光压缩、归一化边缘化学缺陷）
7. 多尺度亮度颗粒（含季节调制）
8. 显影不均匀与撕拉片边缘（含季节调制）
9. 暗角
10. 相纸边框合成（完全独立于季节显影）

## 5. 数据持久化与向后兼容
- **iOS**：`DevelopmentSnapshot` 作为可选字段存入 `ImageAdjustments`（`Artwork.adjustmentsData`）。
- **Android**：`DevelopmentSnapshot` 作为可选字段存入 `MomentMetadata`（`ArtworkEntity.momentJson`），不破坏现有 Room Schema。
- 历史照片不含 `DevelopmentSnapshot` 时保持正常渲染，绝不伪造历史温度或批量重新显影。
