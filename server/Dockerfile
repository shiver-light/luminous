FROM golang:1.22-alpine AS builder

WORKDIR /src

RUN apk add --no-cache git ca-certificates tzdata

ARG GOPROXY=https://goproxy.cn,https://proxy.golang.org,direct
ENV GOPROXY=${GOPROXY}

COPY go.mod go.sum ./
RUN go mod download

COPY . .

ARG VERSION=0.1.0
RUN CGO_ENABLED=0 GOOS=linux go build \
    -trimpath \
    -ldflags="-s -w -X github.com/luminous-photo/luminous/server/internal/version.BuildVersion=${VERSION}" \
    -o /out/luminous \
    ./cmd/luminous

FROM alpine:3.20

RUN apk add --no-cache ca-certificates tzdata \
    && addgroup -S luminous \
    && adduser -S -G luminous -u 10001 luminous \
    && mkdir -p /data/photos /app/configs \
    && chown -R luminous:luminous /data /app

WORKDIR /app

COPY --from=builder /out/luminous /usr/local/bin/luminous
COPY --from=builder /src/configs /app/configs

USER luminous

EXPOSE 8080

HEALTHCHECK --interval=15s --timeout=3s --start-period=10s --retries=3 \
    CMD ["/usr/local/bin/luminous", "healthcheck"]

ENTRYPOINT ["/usr/local/bin/luminous"]
CMD ["-config", "/app/configs/development.yaml"]
