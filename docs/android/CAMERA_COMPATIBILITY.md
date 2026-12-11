# Luminous Android 相机兼容性与降级策略

## 1. 功能降级策略（能力驱动，禁止机型硬编码）

| 硬件能力缺失场景 | 降级行为 |
| --- | --- |
| 固定焦距摄像头（无 AF 或 `minFocusDistance == 0`） | 仅提交 `FLAG_AE`/`FLAG_AWB` 测光，不显示 AF 对焦成功；长按锁定仅尝试 AE Lock（若支持） |
| 不支持 `CONTROL_AE_LOCK_AVAILABLE` | 长按锁定仅执行 CameraX `disableAutoCancel()` AF Lock，徽章仅显示 `AF LOCK` |
| 不支持曝光补偿（`!isExposureCompensationSupported`） | 隐藏对焦框旁太阳图标与 EV 滑块，忽略纵向 EV 滑动 |
| 无闪光灯单元（如部分前置镜头、`!hasFlash`） | 隐藏顶部闪光灯切换按钮，强制 `ImageCapture.FLASH_MODE_OFF` |
| 固定 1x 镜头（`maxZoom <= minZoom + 0.05`） | 隐藏底部倍率选择器，禁用捏合变焦 |
| 无广角镜头（`minZoom >= 1.0`） | 候选倍率 `[0.5, 0.6, 1, 2, 3, 5]` 自动过滤掉 `< minZoom` 的超广角项 |
| 无重力/加速度传感器 | 水平仪无更新时不阻塞拍摄 |

## 2. 已验证设备

| 设备型号 | 系统 / API | 验证方式 | 状态 |
| --- | --- | --- | --- |
| `Medium_Phone_API_37.0` | Android 17 (API 37) 模拟器 | Compose UI 导航测试 + 冷启动 | 已验证导航，虚拟相机不代表真机 3A 硬件 |
| `HONOR MEY-AN00` | Android 16 (API 36) 真机 | USB ADB 真机安装 + `:app:connectedDebugAndroidTest` + 真机相机交互实测 | 后摄（ID 0, `LEVEL_3`, `1.0x..8.0x`, `EV -24..24 step 1/6`, `AF/AE 1/1`, `AE/AWB Lock`, `Flash`）与前摄（ID 1, 固定焦距 `AF Modes: 0`, 无闪光灯）均实测通过；点击对焦、EV `+1.2` 调节、长按 `AE / AF LOCK`、前后摄切换与诊断弹窗均已验证 |

## 3. 已知兼容性注意事项

- **逻辑多摄与超广角**：部分 Android 机型 CameraX 默认后置逻辑摄像头 `minZoomRatio` 为 `1.0`（或需 `ZoomState` 暴露 `< 1.0` 才可切换超广角），`CameraCapabilityDetector` 严格以实际 `zoomState.minZoomRatio..maxZoomRatio` 为准，不假设所有机型开放 `0.5x`/`0.6x`。
- **AE Lock 与 EV 联动**：部分 Camera2 实现中开启 `CONTROL_AE_LOCK` 后可能锁定当前曝光，但仍按设备实际 `setExposureCompensationIndex` 返回结果更新 UI，不做预设假设。
- **Preview 与 ImageCapture 差异**：设备 ISP 降噪、多帧 HDR 合成或闪光灯预闪可能导致成片与预览存在细微亮度/动态范围差异，属设备硬件正常特性。
