# 灵光摄影 Luminous — Phase 8 正式生产部署指南（Linux）

本文档面向 **Ubuntu Linux (amd64 / arm64)** 云服务器，使用 Docker Compose、PostgreSQL 17、Caddy 自动 HTTPS（`https://api.shiverlight.date`）以及兼容 AWS SigV4 的对象存储（Cloudflare R2 / AWS S3 / MinIO）。

## 1. 环境准备

1. 安装 Docker Engine 与 Docker Compose v2，确保开放端口 `80/tcp` 与 `443/tcp`。
2. 将域名 `api.shiverlight.date` A/AAAA 记录指向服务器公网 IP。
3. 创建数据目录并设置权限：

```bash
sudo mkdir -p /srv/luminous/{postgres,photos,logs,backups,caddy/data,caddy/config}
sudo chown -R "$USER":"$USER" /srv/luminous
```

## 2. 密钥与环境变量配置

```bash
cp deploy/.env.prod.example deploy/.env.prod
chmod 600 deploy/.env.prod
```

生成强随机密钥并填入 `deploy/.env.prod`（禁止提交 `.env.prod` 至 Git）：

```bash
openssl rand -hex 32   # 用于 AUTH_TOKEN_SECRET（至少 32 字符）
openssl rand -base64 24 # 用于 POSTGRES_PASSWORD
```

必填项：
- `POSTGRES_PASSWORD`
- `AUTH_TOKEN_SECRET`（生产环境强制要求至少 32 位且不能包含占位符）
- `STORAGE_DRIVER=s3` 及 `S3_ENDPOINT`、`S3_REGION`、`S3_BUCKET`、`S3_ACCESS_KEY_ID`、`S3_SECRET_ACCESS_KEY`

上线前执行预检：

```bash
./deploy/scripts/prod-preflight.sh
```

## 3. 启动与自动数据库迁移

`deploy/compose.prod.yaml` 会在 `postgres` 健康后自动执行 `migrate`（`server/migrations/` `000001`–`000006`），迁移成功后再启动 `api` 与 `caddy`：

```bash
docker compose --env-file deploy/.env.prod -f deploy/compose.prod.yaml up -d --build
```

验证服务：

```bash
curl -fsS https://api.shiverlight.date/health
curl -fsS https://api.shiverlight.date/ready
```

## 4. 监控与指标

- 存活探针：`GET /health`
- 就绪探针（检查 PostgreSQL + Object Storage 连通性）：`GET /ready`
- 轻量 Prometheus 指标（已由 [Caddyfile](file:///Users/raymond/src/Luminous/deploy/Caddyfile) 限制仅内网/本机访问）：`GET /metrics`
  - `luminous_uptime_seconds`
  - `luminous_http_requests_total`
  - `luminous_http_errors_5xx_total`
  - `go_goroutines` / `go_memstats_alloc_bytes`

## 5. 定时备份与校验演练

使用 [backup-verify.sh](file:///Users/raymond/src/Luminous/deploy/scripts/backup-verify.sh) 执行每日备份、gzip 完整性校验、SHA-256 摘要生成及过期清理（默认保留 14 天）：

```cron
15 3 * * * /opt/Luminous/deploy/scripts/backup-verify.sh >> /srv/luminous/logs/backup.log 2>&1
```
