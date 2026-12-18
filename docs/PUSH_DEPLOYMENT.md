# 灵光摄影 Luminous — 腾讯云生产环境推送部署手册

> 所有示例均为脱敏占位符，严禁将 `.p8` 私钥、`.env` 或 `push_info/` 提交到 Git 或打包进 Docker 镜像。

## 1. 准备密钥存放目录与上传 `.p8`

在腾讯云 Ubuntu 服务器上执行：

```bash
sudo mkdir -p /srv/luminous/secrets
sudo chown -R 10001:10001 /srv/luminous/secrets
sudo chmod 700 /srv/luminous/secrets
```

从本地安全上传 APNs `.p8` 文件（切勿放进 Git 仓库或镜像构建目录）：

```bash
scp -i ~/.ssh/<your_key>.pem /path/to/AuthKey_XXXXXXXXXX.p8 ubuntu@<SERVER_IP>:/tmp/apns.p8
ssh -i ~/.ssh/<your_key>.pem ubuntu@<SERVER_IP> \
  "sudo mv /tmp/apns.p8 /srv/luminous/secrets/apns.p8 && sudo chown 10001:10001 /srv/luminous/secrets/apns.p8 && sudo chmod 400 /srv/luminous/secrets/apns.p8"
```

## 2. 配置生产环境变量 (`deploy/.env.prod`)

参考 `deploy/.env.prod.example` 在服务器 `deploy/.env.prod` 中新增/更新：

```dotenv
PUSH_ENABLED=true
PUSH_WORKER_ENABLED=true
PUSH_WORKER_INTERVAL=2s
PUSH_MAX_RETRIES=4

APNS_ENABLED=true
APNS_KEY_ID=<YOUR_APNS_KEY_ID>
APNS_TEAM_ID=<YOUR_APPLE_TEAM_ID>
APNS_BUNDLE_ID=com.ray.Luminous
APNS_PRIVATE_KEY_PATH=/run/secrets/apns.p8

JPUSH_ENABLED=true
JPUSH_APP_KEY=<YOUR_JPUSH_APP_KEY>
JPUSH_MASTER_SECRET=<YOUR_JPUSH_MASTER_SECRET>
```

确认权限：

```bash
chmod 600 deploy/.env.prod
```

## 3. Docker Compose 只读挂载说明

`deploy/compose.prod.yaml` 已配置将主机 `${DATA_ROOT:-/srv/luminous}/secrets` 只读挂载到容器 `/run/secrets:ro`，因此容器内读取 `/run/secrets/apns.p8` 无需重启镜像即可替换密钥。

## 4. 数据库迁移、重新构建与启动

```bash
cd /path/to/Luminous/deploy
docker compose --env-file .env.prod -f compose.prod.yaml up -d --build migrate api
```

(`migrate` 服务会自动执行 `000015_push_outbox_and_tokens.up.sql`。)

## 5. 验证与排查

1. **检查推送模块初始化日志**：
   ```bash
   docker logs luminous-prod-api | grep push_service_initialized
   ```
   确认 `apns_ready=true`、`jpush_ready=true`。
2. **检查设备注册情况**（仅查脱敏摘要，不查完整 Token）：
   ```bash
   docker exec -it luminous-prod-postgres psql -U luminous -d luminous -c \
     "SELECT platform, provider, environment, enabled, updated_at, last_success_at, last_error FROM device_push_tokens ORDER BY updated_at DESC LIMIT 20;"
   ```
3. **查看推送投递与失败记录**：
   ```bash
   docker exec -it luminous-prod-postgres psql -U luminous -d luminous -c \
     "SELECT event_type, status, retry_count, last_error, created_at, sent_at FROM push_outbox ORDER BY created_at DESC LIMIT 20;"
   ```
   或查看容器结构化日志：
   ```bash
   docker logs luminous-prod-api | grep push_delivery
   ```
4. **安全测试单用户推送（需管理员在服务器显式执行）**：
   ```bash
   docker exec -it luminous-prod-api /usr/local/bin/luminous push test --user-id <USER_UUID> --event partner_captured
   ```

## 6. 回滚与密钥轮换

- **紧急关闭推送（不影响核心摄影业务）**：将 `deploy/.env.prod` 中 `PUSH_ENABLED=false`（或单独关闭 `APNS_ENABLED=false` / `JPUSH_ENABLED=false`），执行 `docker compose --env-file .env.prod -f compose.prod.yaml up -d api`。
- **回滚数据库迁移**：仅在确认无数据依赖时执行 `migrate ... down 1` 回滚 `000015_push_outbox_and_tokens`。
- **轮换 APNs Key 或 JPush Master Secret**：
  - 替换 `/srv/luminous/secrets/apns.p8`（保持 `chmod 400` 与 `10001:10001` 属主）并更新 `APNS_KEY_ID`；或更新 `JPUSH_MASTER_SECRET`。
  - 重启 `api` 容器生效：`docker compose --env-file .env.prod -f compose.prod.yaml restart api`。
