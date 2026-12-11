# Luminous Android 胶片与相纸渲染迁移方案

> 参考基准：`ios/Luminous/Services/FilmEngine/FilmEngine.swift`、`Effects/MetalFilmProcessors.swift`、`Effects/PaperRenderer.swift`、`Shaders/FilmClassics.metal`

## 1. iOS 现有渲染管线拆解

iOS 端 `FilmEngine.renderCIImage` 采用 **extended sRGB 工作空间 + sRGB 输出空间**，严格按以下 10 阶段顺序执行（参数来源于 `shared/film/profiles/*.json`）：

1. **方向与色彩空间归一化**：应用 EXIF 方向并平移至原点，使用 `CIColorClamp` 将像素钳位至 `[0, 1]`。
2. **曝光微调与裁切**：应用用户 `extraAdjustments.exposure`（EV），按 `PaperTemplate.imageAspectRatio` 居中 Aspect-Fill 裁切至目标成像尺寸（`preview` 按 `maxDimension` 缩放，`fullResolution` 使用模板 `imageWidth × imageHeight`）。
3. **镜头柔焦（Lens Softness）**：高斯模糊（半径 `softnessRadius * resolutionScale`）后以 `0.42` 透明度混合，保留中心锐度与柔焦光晕。
4. **高光溢出（Highlight Bloom）**：仅提取高光区域模糊后柔和叠加，避免全图起雾。
5. **胶片色彩响应与 3D LUT**：
   - 若 `lutFileName != null`，应用 `.cube` 3D LUT（当前 4 款 Polaroid Classics 均为 `null`）。
   - 应用组合对比度与饱和度（`profile.contrast * extra.contrast`、`profile.saturation * extra.saturation`）。
   - 色温补偿：基于 `6500 + warmthOffsetKelvin + extra.warmth * 1000` 映射至 `6500K`。
   - 阴影与高光偏色（`shadowTintRGB` / `highlightTintRGB`）。
6. **5 点色调曲线（Tone Curve）**：直接输入 `toneCurvePoints`（已包含 `blackPoint` 与 `whitePoint`，不再重复映射）。随后叠加用户 `sharpness`、`highlights`、`shadows` 调整。
7. **多尺度胶片颗粒（Metal GPU，仅 Full Resolution）**：基于亮度的多尺度伪随机颗粒（`grainAmount`、`seed`）。
8. **低频显影不均与撕拉边（Metal GPU，仅 Full Resolution）**：基于 `developmentVariation` 与 `edgeIrregularity` 生成有机边缘与显影起伏。
9. **暗角（Vignette）**：以 `vignetteAmount`（半径参数 `1.65`）压暗四角。
10. **相纸合成（PaperRenderer）**：在独立底图上填充 `paperHex`，使用 `SplitMix64(seed ^ 0x13572468)` 绘制微颗粒肌理，绘制成像窗口外框压痕与内侧斜角高光（`classic`/`spectra`）或外框细线（`peelApart`），最后将成片贴入 `imageRect`。

## 2. Android 渲染技术选型

| 方案 | 适用范围 | 优势 | 局限 | 结论 |
| --- | --- | --- | --- | --- |
| **OpenGL ES 3.0 + GLSL Fragment Shader（离屏 FBO）** | 离线成片渲染 + 实时取景预览 | 原生 GPU 加速、单 Pass/多 Pass 精确复现 `FilmClassics.metal` 数学公式、无 NDK 体积膨胀 | 需编写 EGL 上下文管理与着色器 | **推荐主方案** |
| **CameraX + `GLSurfaceView` / `SurfaceTexture`** | 相机实时预览 | 可直接将相机 OES 纹理接入同一套 GLSL 色彩/暗角预览管线 | 需注意前后置旋转与镜像矩阵 | **推荐预览集成方案** |
| **Android `Bitmap` / `RenderScript`替代 (`Toolkit`)** | 轻量缩略图或 `Canvas` 相纸合成 | 实现简单、`PaperRenderer` 底图与边框可用 `Canvas` 精确绘制 | 纯 CPU 处理大图颗粒与模糊较慢 | **用于相纸底图合成与降级回退** |
| **C++ 公共图像处理引擎** | 未来双端像素级统一 | 算法只需维护一份 | 增加 NDK/CMake 复杂度；Phase 1 规范明确暂不引入 | **暂不引入** |

## 3. 关键跨平台一致性对齐点

1. **坐标原点**：iOS CoreGraphics `PaperRenderer` 使用左下角原点（`bottomInset`），Android `Canvas` / GLSL 纹理坐标需严格以 `shared/paper/templates.json` 的 `top-left` 定义为准，确保成片贴入的 `leftInset`、`topInset`、`imageWidth`、`imageHeight` 完全一致。
2. **伪随机数确定性**：Android 端颗粒与相纸微纹理同样实现 `SplitMix64`（注意 Kotlin `ULong` 无符号右移与溢出语义与 Swift `UInt64` 一致），保证同一 `renderSeed` 在两端呈现一致的颗粒分布风格。
3. **色温与曲线公式**：色温矩阵与 5 点三次样条插值（Tone Curve）需在 GLSL 中按 sRGB 线性/伽马空间严格验证，禁止“按胶片名字凭感觉调色”。

## 4. 跨平台成像一致性验证方案

在 Phase 4 实现胶片引擎时，按以下流程验证：

1. 在 `shared/testdata/film-reference/` 中放置 3 张标准输入测试图（人像/肤色、高对比建筑、低光室内）。
2. 使用 iOS `FilmEngine` 分别以 4 款 `shared/film/profiles/*.json` 渲染出黄金参考输出图（含相纸与不含相纸各一组）。
3. Android OpenGL ES 管线使用完全相同的输入图、Profile JSON 与固定 `seed = 42` 渲染输出。
4. 计算两端输出图像的直方图偏差、平均色差（Delta-E / RGB RMSE）及有效成像区域像素对齐度，并辅以人工目视对比。
