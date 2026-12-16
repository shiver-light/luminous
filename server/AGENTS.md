# Luminous Go Server 开发规范

- 本服务位于 `server/`，采用 Go + Gin + GORM + PostgreSQL 17。
- 保持 Local First 原则：服务器离线不得影响移动端个人摄影功能。
- 禁止在源码、YAML 示例、Dockerfile、日志或测试快照中硬编码数据库密码或 Cloudflare Tunnel Token。
- 公网接口严禁泄露堆栈信息、DSN、本机绝对路径或敏感配置。
- `LocalStorage` 必须拒绝绝对路径、路径穿越与符号链接逃逸，写入使用临时文件原子重命名。
