# Luminous Android 原生相机系统架构

## 1. 架构分层

```text
CameraScreen (Compose UI)
  ├── CameraPreviewGestureOverlay (手势优先级状态机)
  ├── FocusReticleOverlay (52dp 香槟金对焦框 + EV 指示 + 锁定徽章)
  └── CameraDiagnosticDialog (仅 BuildConfig.DEBUG)
        │
        ▼  StateFlow<CameraState>
CameraXController (UseCaseGroup + Shared ViewPort + SessionGeneration)
  ├── CameraCapabilityDetector (CameraInfo + Camera2CameraInfo)
  ├── Camera2InteropController (CONTROL_AE_LOCK + CaptureResult 3A 观测)
  ├── ZoomController (限幅 + 防并发积压)
  ├── FocusController (PreviewView.meteringPointFactory + 3s 自动取消 / disableAutoCancel)
  ├── ExposureController (Index <-> EV 换算与限幅)
  └── FlashController (OFF / ON / AUTO / TORCH 互斥协调)
```

## 2. iOS 与 Android 相机功能映射

| 功能 | iOS 参考 (`CameraService` / `CameraView`) | Android 实现 | 说明 |
| --- | --- | --- | --- |
| 预览与捕获一致性 | `AVCaptureSession` + `AVCapturePhotoOutput` | `UseCaseGroup` + `PreviewView.viewPort` | 共享裁剪与旋转方向 |
| 设备能力检测 | `AVCaptureDevice` + `CameraCapabilities` | `CameraCapabilityDetector` (`Camera2CameraInfo`) | 每次绑定/切换摄像头重检 |
| 双指变焦 | `UIPinchGestureRecognizer` + `videoZoomFactor` | `CameraPreviewGestureOverlay` + `ZoomController` | 禁止使用 `graphicsLayer.scale` |
| 快速倍率按钮 | `CameraZoomPreset` (`0.5×`/`1×`/`2×`...) | `CameraCapabilities.filterZoomPresets` | 仅展示设备实际支持倍率，长按展开滑杆 |
| 点击对焦与测光 | `focusPointOfInterest` + 3s 自动恢复 | `PreviewView.meteringPointFactory` + `3s` `setAutoCancelDuration` | 固定焦距摄像头不伪造 AF 成功 |
| 长按对焦锁定 | `longPressLock` + `aeAfLocked` | `disableAutoCancel()` + `Camera2InteropController.setAeLock` | 区分 `AE / AF LOCK`、`AF LOCK` 与 `AE LOCK` |
| 曝光补偿 EV | `exposureTargetBias` 滑杆 | `CameraControl.setExposureCompensationIndex` | 对焦框旁纵向滑动调节，`EV = Index * Step` |
| 闪光灯与补光 | `AVCaptureDevice.FlashMode` | `FlashController` (`OFF`/`ON`/`AUTO`/`TORCH`) | 互斥管理 Torch 与 `ImageCapture.flashMode` |
| 水平仪 | `CMMotionManager` | `MotionLevelMonitor` (`SensorManager`) | ±1.5° 显示「水平」 |

## 3. 手势优先级与冲突隔离

`CameraPreviewGestureOverlay` 在单次 `awaitEachGesture` 状态机中强制执行以下优先级：

1. **多指捏合变焦（最高）**：检测到 `>= 2` 根手指立即取消长按计时器，连续回调 `setZoom`，不触发对焦或锁定。
2. **曝光纵向滑动**：对焦框显示且支持 EV 时，单指纵向位移超过 `touchSlop` 且 `|dy| > |dx|`，调节 EV，不触发单击对焦。
3. **长按锁定**：单指静止保持 `>= 450ms` 触发 AF/AE 锁定，抬起时不触发单击。
4. **单击对焦**：仅当未发生多指、未滑动、未长按时在指针抬起瞬间触发。

## 4. 对焦与锁定状态机

- `Idle` → 单击 → `Focusing` → 收到 `FocusMeteringResult.isFocusSuccessful == true` → `Focused`（3 秒后若未锁定自动恢复 `Idle`）。
- `Focusing` → 收到 `isFocusSuccessful == false` → `FocusFailed`。
- 长按 → `Focusing` → AF 成功且支持 AE Lock → `FocusLocked` + `AE_AF_LOCK`（若不支持 AE Lock 则仅 `AF_LOCK`；若 AF 失败则 `FocusFailed` + `LOCK_FAILED`，绝不伪造锁定成功）。
- 单击「轻点解锁」徽章、再次单击取景框、切换镜头或页面 `onDispose` 均解除锁定并恢复连续自动对焦。
