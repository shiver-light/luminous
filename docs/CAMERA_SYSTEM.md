# 灵光摄影相机系统架构（Camera System）

## 1. 设计理念

灵光摄影限制的是**每天只有一次有效拍摄机会**，而不是限制摄影创作能力。用户可以无限次进入相机、切换镜头、调整变焦、曝光、白平衡、感光度、快门速度、手动对焦、实时胶片滤镜、构图网格、水平仪与自拍定时，但所有控制均服务于“每天一次快门”的克制仪式感。

## 2. 模块架构

相机模块采用分层、单向状态流与串行设备隔离设计：

- **`CameraModels`（`Luminous/Features/Camera/CameraModels.swift`）**：
  - `CameraCapabilities`：描述当前物理/虚拟摄像头的真实能力（可用倍率预设、设备最小/最大 `videoZoomFactor`、用户倍率映射除数、支持闪光灯模式、曝光补偿范围、ISO 范围、曝光时间范围、手动对焦支持、前后摄支持）。
  - `CameraControlState`：相机 UI 与设备参数的单一真实数据源（闪光灯模式、网格、水平仪、显示倍率、EV、AE/AF 锁定、胶片预设、白平衡、手动曝光、手动对焦、自拍定时、当前展开面板）。
  - `CameraFlashMode` / `CameraFilmPreset` / `CameraTimerOption` / `CameraParameterPanelKind`。
- **`CameraService`（`Luminous/Services/CameraService.swift`）**：
  - 全部 `AVCaptureSession` 配置、`AVCaptureDevice` 参数锁定（`lockForConfiguration()`）与拍照捕获均在专用串行队列 `luminous.camera.session` 上执行，不阻塞主线程。
  - 提供真实设备能力查询、虚拟多摄倍率映射、平滑变焦、点击对焦与 AE/AF 锁定、EV 补偿、色温/色调白平衡增益、自定义 ISO 与快门速度、手动镜头对焦位置、前后摄像头切换以及后台视频帧实时滤镜预览。
- **`CameraViewModel`（`Luminous/Features/Camera/CameraViewModel.swift`）**：
  - 编排每日快门状态检查（`ShutterGate`）、相机预检（`preflight()`）、倒计时定时拍摄、非破坏性滤镜参数落盘（`Artwork.adjustmentsData`）、延迟显影与本地通知调度。
  - 所有拍摄前参数调整、切换镜头、切换摄像头、取消未完成的自拍倒计时均不消耗快门资格。
- **`CameraParameterDial`（`Luminous/Features/Camera/CameraParameterDial.swift`）**：
  - 通用横向刻度组件，支持连续/离散/非线性刻度映射、等宽数字、香槟金当前值高亮、触觉反馈、AUTO/RESET 恢复及 VoiceOver 可调节（`adjustable`）支持。
- **`CameraOverlayView`（`Luminous/Features/Camera/CameraOverlayView.swift`）**：
  - 三分法九宫格、CoreMotion 水平仪（接近水平 ±1.5° 香槟金高亮）、四角细线对焦框（自动淡出）、`AE / AF LOCK` 徽章与自拍倒计时浮层。所有辅助线仅用于取景预览，绝不写入最终照片。
- **`CameraView`（`Luminous/Features/Camera/CameraView.swift`）**：
  - 沉浸式墨黑（`#0C0D0C`）全屏相机界面，进入后隐藏底部主 Tab Bar，底部三列为「返回」「唯一快门」「翻转摄像头」。同一时间最多展开一个参数面板。

## 3. 设备能力查询与 Zoom 倍率映射

- 优先通过 `AVCaptureDevice.DiscoverySession` 查询后置虚拟多摄设备（`.builtInTripleCamera` → `.builtInDualWideCamera` → `.builtInDualCamera` → `.builtInWideAngleCamera`），前置使用 `.builtInWideAngleCamera`。
- 通过 `virtualDeviceSwitchOverVideoZoomFactors` 识别超广角（`0.5×`）与广角（`1×`）的切换分界点 `displayScaleDivisor`：
  - 若存在超广角起步分界点（例如 `switchOver[0] == 2`），则 `videoZoomFactor = 1.0` 对应用户 `0.5×`，`videoZoomFactor = 2.0` 对应用户 `1×`（即 `displayZoom = videoZoomFactor / 2.0`）。
  - 若广角起步，则 `displayScaleDivisor = 1.0`（`displayZoom = videoZoomFactor`）。
- 仅展示设备实际支持的光学/常用倍率预设（如 `.5`、`1`、`2`、`3`），不支持的倍率不展示；最大倍率受 `activeFormat.videoMaxZoomFactor` 限制（上限 8× 显示倍率）。

## 4. 参数控制与自动/手动模式规则

- **曝光补偿（EV）**：自动曝光模式下调节 `exposureTargetBias`，受限于 `device.minExposureTargetBias...maxExposureTargetBias`；进入手动曝光（自定义 ISO / 快门速度）时 EV 自动置为不可用或切回自动曝光后恢复。
- **手动曝光（ISO 与快门速度）**：由统一的手动曝光状态管理；任一项调整即进入 `.custom` 曝光模式，使用 `setExposureModeCustom(duration:iso:)` 并严格钳位至 `activeFormat.minISO...maxISO` 和 `minExposureDuration...maxExposureDuration`。点击 `AUTO` 恢复 `.continuousAutoExposure`。
- **白平衡（WB）**：支持自动白平衡（`.continuousAutoWhiteBalance`）与手动色温（2500K–8000K 钳位至设备最大白平衡增益 `maxWhiteBalanceGain`）。
- **手动对焦（MF）**：在 `isLockingFocusWithCustomLensPositionSupported` 支持时允许调整 `lensPosition`（0.0 近端 ~ 1.0 远端），不将 `lensPosition` 误标为物理距离；点击 `AUTO` 恢复 `.continuousAutoFocus`。
- **AE/AF 锁定**：长按取景画面时同时设置对焦与测光点并切换为 `.locked`；切换镜头/摄像头或切换手动曝光/手动对焦时自动解除并同步 UI 状态。

## 5. 实时胶片滤镜管线

- 内置 7 种预设：原色、暖调胶片、冷调胶片、黑白、低饱和、复古、高反差，全部映射为 `ImageAdjustments`。
- 预览阶段：`原色` 直接使用硬件 `AVCaptureVideoPreviewLayer` 零开销预览；选择其他胶片预设时，通过 `AVCaptureVideoDataOutput` 在后台串行队列使用复用 `CIContext` 渲染预览层覆盖视图（丢弃过期帧，不阻塞主线程）。
- 拍摄阶段：原图按原始字节无损保存到 `Originals/`，仅将选中预设对应的 `ImageAdjustments` 写入 `Artwork.adjustmentsData`，显影后可继续非破坏性编辑或重置为原图，待显影阶段仍严格禁止泄露预览。

## 6. 唯一快门保护与生命周期

- 唯一快门入口仍为 `ShutterGate.capture(using:)`：先持久化核销当天资格，再调用 `CameraService.capture()`。
- 倒计时（3s / 10s）期间若用户取消、退出相机页面或 App 进入后台，立即取消倒计时且**不消耗快门资格**。
- 摄像头切换期间禁用快门触发；进入相机开启预览与水平仪传感器，离开相机或进入后台时立即停止 `AVCaptureSession` 与 `CMMotionManager`。

## 7. 设备兼容性、异常处理与测试边界

- 不假设所有 iPhone 拥有超广角或长焦镜头，不假设存在前置闪光灯。
- 模拟器无真实 `AVCaptureDevice` 硬件，模拟器用于验证布局、参数面板互斥、状态机与业务逻辑（使用 `FakeClock` 与 `MockCameraService`）；真实多摄切换、连续变焦、曝光/ISO/快门/白平衡/MF 物理效果与实时滤镜帧率须在真机 iPhone 上验收。
