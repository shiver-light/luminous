# 灵光摄影 · 瞬间档案（Moment Archive）

## 1. 产品目标

瞬间档案为每一张通过每日唯一快门拍摄的作品记录按下快门那一刻的时间、方向、自然光照、月相、拍摄姿态、摄影参数、天气与位置（按隐私授权）。体验采用「正面欣赏作品 + 背面阅读瞬间」的双层结构：

- **正面（`PhotoDetailView`）**：以照片为绝对视觉主体，下方保留一行轻量注释、最多三项「瞬间摘要（Moment Summary）」与「瞬间档案」入口，支持沉浸式全屏缩放欣赏。
- **背面（`MomentArchiveView`）**：以杂志目录式章节呈现完整时间与环境记录，按有效数据动态隐藏空章节并连续编号。

## 2. 页面导航与数据共享

```text
时光日历 → PhotoDetailView（照片详情） → MomentArchiveView（瞬间档案）
                 ↓
         PhotoFullScreenView（全屏欣赏）
```

- 详情页与档案页共享同一 `Artwork` 记录、同一照片文件与同一 `MomentMetadata` 数据源，不重复存储原图或元数据副本。
- 进入详情页与档案页时隐藏主 Tab Bar，保留系统原生右滑返回手势；从档案页返回详情页保留原有滚动位置与状态。

## 3. 作品编号规则

- 每条新拍摄的 `Artwork` 在保存时分配顺序递增、不可变的 `archiveNumber`（如 `1, 2, 3...`，界面格式化为 `No.001`）。
- 作品编号持久化在 SwiftData `Artwork` 上，不因删除其他作品或日历排序而变化。
- 历史旧作品无 `archiveNumber` 时不伪造编号，界面自动隐藏编号字段。

## 4. 瞬间摘要与档案章节规则

- **瞬间摘要（`MomentSummarySelector` + `MomentSummaryView`）**：离线优先动态候选机制（P1 拍摄方向 → P2 当时天气 → P3 自然光照 → P4 拍摄姿态 → P5 月相 → P6 35mm 等效焦距 → P7 曝光时间 → P8 ISO），最多取 3 项有效字段，不依赖 WeatherKit 或位置权限即可展示离线环境与摄影信息：
  - 3 项：横向三列等宽（微型罗盘/天气/光照/姿态线稿/月相/EXIF 图标 + 数值 + 字段名）。
  - 2 项：横向双列均匀分布，不留空列。
  - 1 项：不展示独立摘要区域，直接合并至「瞬间档案」入口右侧，整行可点击进入档案页。
  - 0 项：隐藏摘要区域；若无任何档案内容则隐藏整个档案入口，严禁展示「暂无天气」等无效占位。
  - 点击任意摘要项跳转档案页并定位至对应章节；天气异步补全后以轻量淡入更新。
- **档案章节**：依次为 `DIRECTION · 拍摄方向`、`ATMOSPHERE · 当时天气`、`LIGHT & SKY · 光与天际`、`PERSPECTIVE · 拍摄姿态`、`CAMERA · 摄影参数`、`LOCATION · 拍摄位置`。无数据的章节自动隐藏，编号按实际显示顺序从 `01` 连续生成。

## 5. 方向、钟点与姿态计算规则

- **镜头光轴方向（`CameraOrientationService`）**：基于 `CMMotionManager` 与 `CLLocationManager`（授权时）计算真实镜头光轴在水平面的投影方位角（北 0°、东 90°、南 180°、西 270°，顺时针增加），区分后置/前置摄像头、横竖屏与仰俯角。
- **钟点方向映射**：将 `0°–360°` 映射至 12 小时制最近整点（每 30° 一小时，半钟点边界 `15°` 向顺时针整点取整，`≥ 345°` 或 `< 15°` 均归为 `12点钟方向`）。
- **传感器精度与垂直退化**：当镜头仰俯角绝对值 `> 78°`（接近垂直向上/向下）或传感器不可用时，不展示不可靠的方位角与钟点方向；磁北数据保留简洁「磁北」标识，不伪装为真北。
- **拍摄姿态阈值（`CameraPerspectiveView`）**：仰俯角 `< -10°` 为俯视（`今天，你低头寻找细节。`），`-10°...+10°` 为平视（`今天，你平视着眼前的生活。`），`> +10°` 为仰望（`今天，你抬头看了世界。`）。

## 6. 天文与天气规则

- **太阳位置与光照时段（`SolarPositionCalculator`）**：纯本地离线天文算法计算太阳高度角、方位角、日出/正午/日落与距离日出/日落时间，按集中阈值划分 `Night`、`Dawn`、`Blue Hour`、`Golden Hour`、`Morning`、`Daylight`、`Noon`、`Dusk`。正确处理时区、夏令时、极昼/极夜及无位置降级。
- **月相（`LunarPhaseCalculator`）**：纯本地离线计算 8 种标准月相、月面照亮比例与月龄，无需位置权限。
- **天气（`WeatherMetadataService`）**：使用 Apple WeatherKit 异步获取（状态：`pending` / `available` / `unavailable` / `failed`），绝不阻塞快门或伪造天气。若当前工程未配置 WeatherKit Entitlement 或开发者账号权限，天气保持 `unavailable` 并明确记录为环境阻塞项；展示 WeatherKit 数据时附带 Apple Weather 归属标识。

## 7. 采集时机、隐私与唯一快门保护

- 进入相机仅在内存中维护最新传感器采样，不创建记录、不消耗快门。
- 实际拍摄后冻结方向/姿态/位置采样并与 `Artwork` 绑定，从最终成片读取真实 `EXIF`；元数据采集失败绝不阻塞保存或影响快门资格。
- 默认开关：方向（开）、姿态（开）、月相（开）、自然光照（关）、天气（关）、拍摄城市（关）、保存精确位置（关）。仅申请「使用期间」位置权限，绝不申请后台定位。
- **待显影保护**：待显影作品在详情页、档案页、全屏页与分享导出中均不可提前查看或导出。

## 8. 分享与导出模板

1. **纯净照片**：仅导出照片内容（保留处理效果，默认移除 GPS 元数据，无水印/边框）。
2. **摄影作品**：暖白纸张杂志卡片（编号、照片、主题、英文日期、品牌落款）。
3. **瞬间档案**：用户自选信息字段的杂志长图（默认不含精确位置，开启时给出明确提示），通过 `ImageRenderer` 离线生成，不含系统状态栏或交互按钮。

## 9. Android 端传感器、天际线与历史兼容实现

- **传感器采集（`CameraOrientationMonitor`）**：进入相机页按 `SENSOR_DELAY_GAME` 采集，优先 `TYPE_ROTATION_VECTOR` → `TYPE_GEOMAGNETIC_ROTATION_VECTOR` → `TYPE_ACCELEROMETER + TYPE_MAGNETIC_FIELD`（严禁单独使用无北向参考的 `TYPE_GAME_ROTATION_VECTOR`），并按 `SENSOR_DELAY_NORMAL` 采集 `TYPE_LIGHT` 环境照度（lux）。退出相机页或后台立即注销监听，快门按 `elapsedRealtimeNanos` 匹配最近采样快照。
- **光轴与坐标系转换（`CameraOrientationMath`）**：基于旋转矩阵将后置光轴 `(0,0,-1)` / 前置光轴 `(0,0,+1)` 映射至世界东北天坐标系，计算顺时针方位角与俯仰角，并按屏幕旋转角校正水平横滚角；当 `|elevation| > 78°` 或水平投影 `< 0.2` 或磁力计未校准时自动隐藏不可靠方位角；仅在已授权有效位置时通过 `GeomagneticField` 计算磁偏角并标记 `TRUE_NORTH`，否则标记 `MAGNETIC_NORTH`。
- **本地太阳位置与降级（`SolarPositionCalculator`）**：与 iOS 采用同一套离线 NOAA 天文算法，支持南北半球、夏令时与极昼/极夜；无位置权限时隐藏太阳轨迹与日出日落，退化为本地时间估算时段（`LOCAL_TIME_ESTIMATE`），不伪造经纬度。
- **历史兼容**：新增 `solar`、`ambientLight`、`location`、`lightPeriodSource` 字段均为 `MomentMetadata` 可空字段，存于 Room `ArtworkEntity.momentJson`，无需破坏性数据库迁移，历史照片可正常读取。
