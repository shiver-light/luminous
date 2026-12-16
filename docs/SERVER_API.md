# Luminous Server API (Phase 1 & Phase 2)

OpenAPI 3.0 specification: [shared/api/openapi.yaml](../shared/api/openapi.yaml).

## Base URLs

| Environment | Base URL | Notes |
|---|---|---|
| Local (macOS / iOS Simulator) | `http://127.0.0.1:8080` | Bound to `127.0.0.1` only |
| Local (Android Emulator) | `http://10.0.2.2:8080` | Emulator host loopback |
| Staging (Cloudflare Tunnel) | `https://dev-api.shiverlight.date` | TLS via Cloudflare Edge |
| Production (Reserved) | `https://api.shiverlight.date` | Reserved for future release |

## Endpoints

### `GET /health`
Liveness probe. Does not query PostgreSQL.
- **200 OK**: `{"status":"ok","service":"luminous"}`

### `GET /ready`
Readiness probe. Checks PostgreSQL `SELECT 1`, migration readiness (`schema_migrations` / `system_metadata`), and storage root accessibility.
- **200 OK**: `{"status":"ready"}`
- **503 Service Unavailable**: `{"status":"not_ready"}`

### `GET /api/v1/version`
Returns service version and API version.
- **200 OK**:
```json
{
  "code": 0,
  "data": {
    "service": "luminous",
    "version": "0.1.0",
    "apiVersion": "v1",
    "serverTime": "2026-12-15T12:00:00Z"
  },
  "requestId": "..."
}
```

### `GET /api/v1/ping`
Connectivity check.
- **200 OK**:
```json
{
  "code": 0,
  "data": {
    "message": "pong",
    "serverTime": "2026-12-15T12:00:00Z"
  },
  "requestId": "..."
}
```

### `GET /api/v1/time`
Authoritative UTC server timestamp.
- **200 OK**:
```json
{
  "code": 0,
  "data": {
    "unixMillis": 1797336000000,
    "utc": "2026-12-15T12:00:00Z"
  },
  "requestId": "..."
}
```

## Error Envelope

All `400 / 404 / 405 / 413 / 429 / 500` responses return:
```json
{
  "code": 10404,
  "message": "not_found",
  "requestId": "..."
}
```
Every response sets `X-Request-Id` and `Cache-Control: no-store`.
