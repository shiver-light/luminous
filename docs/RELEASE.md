# 灵光摄影发布准备

## 商店文案草案

- 名称：灵光摄影
- 副标题：每天一个命题，一次快门
- 简介：每天获得一个不可更换的摄影命题。认真观察、自由构图，按下一次属于今天的快门。作品可以立即显影，也可以留待设定时间揭晓；日子在摄影日历中慢慢成为一本个人影集。
- 关键词草案：摄影,每日命题,影像日记,摄影日历,胶片,记录生活

## 已准备

- [x] 1024 × 1024 RGB App 图标，位于 `Luminous/Assets.xcassets/AppIcon.appiconset/`。
- [x] App 内相机、相册与通知用途说明。
- [x] 本地隐私说明草案：`docs/PRIVACY.md`。
- [x] Debug 与 Release 模拟器构建。

## 发布阻塞项

- [ ] 确定正式 Bundle ID、Apple 开发团队 Team ID 与签名配置；当前工程保留原始占位 Bundle ID。已连接 iPhone 13 Pro Max，但签名构建因缺少 Team ID 失败，钥匙串无开发签名身份。
- [ ] 在真实 iPhone 完成 `docs/DEVICE_VALIDATION.md` 全部检查并修复问题。
- [ ] 完成 VoiceOver、大字号、减少动态效果、大图内存与冷启动恢复人工验收。
- [ ] 准备实际商店截图与对外隐私政策地址。
- [ ] 核对 App Privacy 问卷并执行签名 Archive、TestFlight 安装与回归。

当前代码已通过模拟器构建与自动化测试，尚未达到发布验收。
