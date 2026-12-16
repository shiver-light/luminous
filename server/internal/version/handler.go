package version

import (
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/middleware"
)

type Handler struct {
	serviceName string
	version     string
	nowFn       func() time.Time
}

func NewHandler(serviceName, version string, nowFn func() time.Time) *Handler {
	if nowFn == nil {
		nowFn = func() time.Time { return time.Now().UTC() }
	}
	return &Handler{
		serviceName: serviceName,
		version:     version,
		nowFn:       nowFn,
	}
}

func (h *Handler) Version(c *gin.Context) {
	c.JSON(http.StatusOK, gin.H{
		"code": 0,
		"data": gin.H{
			"service":    h.serviceName,
			"version":    h.version,
			"apiVersion": "v1",
			"serverTime": h.nowFn().UTC().Format(time.RFC3339),
		},
		"requestId": middleware.GetRequestID(c),
	})
}

func (h *Handler) Ping(c *gin.Context) {
	c.JSON(http.StatusOK, gin.H{
		"code": 0,
		"data": gin.H{
			"message":    "pong",
			"serverTime": h.nowFn().UTC().Format(time.RFC3339),
		},
		"requestId": middleware.GetRequestID(c),
	})
}

func (h *Handler) Time(c *gin.Context) {
	now := h.nowFn().UTC()
	c.JSON(http.StatusOK, gin.H{
		"code": 0,
		"data": gin.H{
			"unixMillis": now.UnixMilli(),
			"utc":        now.Format(time.RFC3339),
		},
		"requestId": middleware.GetRequestID(c),
	})
}
