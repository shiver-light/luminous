package health

import (
	"context"
	"log/slog"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/database"
	"github.com/luminous-photo/luminous/server/internal/storage"
)

type ReadinessChecker interface {
	CheckReady(ctx context.Context) error
}

type DefaultReadinessChecker struct {
	DB      *database.DB
	Storage storage.Storage
}

func (r DefaultReadinessChecker) CheckReady(ctx context.Context) error {
	if err := r.DB.Ping(ctx); err != nil {
		return err
	}
	if _, err := r.DB.CheckMigrationReady(ctx); err != nil {
		return err
	}
	if r.Storage != nil {
		if _, err := r.Storage.Exists(ctx, ".ready_probe_nonexistent"); err != nil {
			return err
		}
	}
	return nil
}

type Handler struct {
	serviceName string
	checker     ReadinessChecker
	logger      *slog.Logger
}

func NewHandler(serviceName string, checker ReadinessChecker, logger *slog.Logger) *Handler {
	return &Handler{
		serviceName: serviceName,
		checker:     checker,
		logger:      logger,
	}
}

func (h *Handler) Live(c *gin.Context) {
	c.JSON(http.StatusOK, gin.H{
		"status":  "ok",
		"service": h.serviceName,
	})
}

func (h *Handler) Ready(c *gin.Context) {
	if h.checker == nil {
		c.JSON(http.StatusServiceUnavailable, gin.H{"status": "not_ready"})
		return
	}
	ctx, cancel := context.WithTimeout(c.Request.Context(), 3*time.Second)
	defer cancel()
	if err := h.checker.CheckReady(ctx); err != nil {
		if h.logger != nil {
			h.logger.Warn("readiness_check_failed", slog.String("error", err.Error()))
		}
		c.JSON(http.StatusServiceUnavailable, gin.H{"status": "not_ready"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"status": "ready"})
}
