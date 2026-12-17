package httpserver

import (
	"fmt"
	"log/slog"
	"net/http"
	"runtime"
	"sync/atomic"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/album"
	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/config"
	"github.com/luminous-photo/luminous/server/internal/extendedplay"
	"github.com/luminous-photo/luminous/server/internal/health"
	"github.com/luminous-photo/luminous/server/internal/middleware"
	"github.com/luminous-photo/luminous/server/internal/pairing"
	"github.com/luminous-photo/luminous/server/internal/photosync"
	"github.com/luminous-photo/luminous/server/internal/push"
	"github.com/luminous-photo/luminous/server/internal/session"
	"github.com/luminous-photo/luminous/server/internal/version"
)

func NewRouter(
	cfg config.AppConfig,
	logger *slog.Logger,
	healthHandler *health.Handler,
	versionHandler *version.Handler,
	authHandler *auth.Handler,
	pairingHandler *pairing.Handler,
	sessionHandler *session.Handler,
	photoSyncHandler *photosync.Handler,
	albumHandler *album.Handler,
	pushHandler *push.Handler,
	playHandler *extendedplay.Handler,
	tokenVerifier middleware.TokenVerifier,
) *gin.Engine {
	if cfg.Environment == "staging" || cfg.Environment == "production" {
		gin.SetMode(gin.ReleaseMode)
	}

	router := gin.New()
	router.HandleMethodNotAllowed = true
	_ = router.SetTrustedProxies(cfg.TrustedProxies)

	var totalRequests atomic.Uint64
	var totalServerErrors atomic.Uint64
	startTime := time.Now().UTC()

	router.Use(
		middleware.RequestID(),
		middleware.Recovery(logger),
		middleware.StructuredLogger(logger),
		func(c *gin.Context) {
			c.Next()
			totalRequests.Add(1)
			if c.Writer.Status() >= http.StatusInternalServerError {
				totalServerErrors.Add(1)
			}
		},
		middleware.NoCache(),
		middleware.BodySizeLimit(cfg.MaxBodyBytes),
		middleware.RateLimit(cfg.RateLimitPerMinute),
	)

	router.NoRoute(func(c *gin.Context) {
		c.JSON(http.StatusNotFound, gin.H{
			"code":      10404,
			"message":   "not_found",
			"requestId": middleware.GetRequestID(c),
		})
	})

	router.NoMethod(func(c *gin.Context) {
		c.JSON(http.StatusMethodNotAllowed, gin.H{
			"code":      10405,
			"message":   "method_not_allowed",
			"requestId": middleware.GetRequestID(c),
		})
	})

	router.GET("/health", healthHandler.Live)
	router.GET("/ready", healthHandler.Ready)
	router.GET("/metrics", func(c *gin.Context) {
		var mem runtime.MemStats
		runtime.ReadMemStats(&mem)
		body := fmt.Sprintf(
			"# TYPE luminous_uptime_seconds gauge\nluminous_uptime_seconds %.3f\n"+
				"# TYPE luminous_http_requests_total counter\nluminous_http_requests_total %d\n"+
				"# TYPE luminous_http_errors_5xx_total counter\nluminous_http_errors_5xx_total %d\n"+
				"# TYPE go_goroutines gauge\ngo_goroutines %d\n"+
				"# TYPE go_memstats_alloc_bytes gauge\ngo_memstats_alloc_bytes %d\n",
			time.Since(startTime).Seconds(),
			totalRequests.Load(),
			totalServerErrors.Load(),
			runtime.NumGoroutine(),
			mem.Alloc,
		)
		c.Data(http.StatusOK, "text/plain; version=0.0.4; charset=utf-8", []byte(body))
	})

	v1 := router.Group("/api/v1")
	{
		v1.GET("/version", versionHandler.Version)
		v1.GET("/ping", versionHandler.Ping)
		v1.GET("/time", versionHandler.Time)

		if authHandler != nil {
			authGroup := v1.Group("/auth")
			{
				authGroup.POST("/register", authHandler.Register)
				authGroup.POST("/challenge", authHandler.Challenge)
				authGroup.POST("/verify", authHandler.Verify)
				authGroup.POST("/refresh", authHandler.Refresh)
			}
		}

		if tokenVerifier != nil {
			protected := v1.Group("")
			protected.Use(middleware.RequireAuth(tokenVerifier))
			{
				if authHandler != nil {
					protected.POST("/auth/logout", authHandler.Logout)
					protected.GET("/auth/me", authHandler.Me)
					protected.GET("/profile", authHandler.GetProfile)
					protected.PATCH("/profile", authHandler.PatchProfile)
				}
				if pairingHandler != nil {
					pairingGroup := protected.Group("/pairing")
					{
						pairingGroup.GET("/status", pairingHandler.Status)
						pairingGroup.POST("/invite", pairingHandler.CreateInvite)
						pairingGroup.POST("/join", pairingHandler.Join)
						pairingGroup.POST("/dissolve", pairingHandler.Dissolve)
					}
				}
				if sessionHandler != nil {
					sessionGroup := protected.Group("/sessions")
					{
						sessionGroup.GET("/current", sessionHandler.Current)
						sessionGroup.POST("", sessionHandler.Create)
						sessionGroup.POST("/:id/join", sessionHandler.Join)
						sessionGroup.POST("/:id/shoot", sessionHandler.Shoot)
						if photoSyncHandler != nil {
							sessionGroup.GET("/:id/photos", photoSyncHandler.ListSessionPhotos)
						}
						if sessionHandler.Together != nil {
							sessionGroup.GET("/together/current", sessionHandler.Together.GetCurrentTogether)
							sessionGroup.GET("/together/context", sessionHandler.Together.GetOrCreateDayContext)
							sessionGroup.POST("/together", sessionHandler.Together.CreateTogether)
							sessionGroup.POST("/:id/confirm", sessionHandler.Together.ConfirmSelectionFirstWins)
							sessionGroup.POST("/:id/eligibility", sessionHandler.Together.ReportEligibility)
							sessionGroup.POST("/:id/selection", sessionHandler.Together.SubmitSelection)
							sessionGroup.POST("/:id/cancel", sessionHandler.Together.CancelSession)
							sessionGroup.POST("/:id/withdraw", sessionHandler.Together.WithdrawSession)
							sessionGroup.POST("/:id/together-shoot", sessionHandler.Together.ShootTogether)
							sessionGroup.POST("/:id/together-reset-shutter", sessionHandler.Together.ResetTogetherShutter)
							sessionGroup.POST("/:id/together-reset-prompt", sessionHandler.Together.ResetTogetherPrompt)
						}
					}
					if sessionHandler.Together != nil {
						togetherGroup := protected.Group("/together")
						{
							togetherGroup.GET("/preferences", sessionHandler.Together.GetPreferences)
							togetherGroup.POST("/preferences", sessionHandler.Together.UpdatePreferences)
							togetherGroup.GET("/cadence", sessionHandler.Together.GetCadence)
							togetherGroup.POST("/cadence", sessionHandler.Together.UpdateCadence)
						}
					}
				}
				if photoSyncHandler != nil {
					photoGroup := protected.Group("/photos")
					{
						photoGroup.POST("/upload-ticket", photoSyncHandler.IssueUploadTicket)
						photoGroup.PUT("/upload/:ticketId", photoSyncHandler.UploadEncryptedPhoto)
						photoGroup.GET("/:id/download", photoSyncHandler.DownloadPhoto)
					}
				}
				if albumHandler != nil {
					albumGroup := protected.Group("/album")
					{
						albumGroup.POST("/artworks", albumHandler.UpsertArtwork)
						albumGroup.GET("/sync", albumHandler.Sync)
						albumGroup.POST("/artworks/:id/letters", albumHandler.AddLetter)
						albumGroup.GET("/artworks/:id/letters", albumHandler.ListLetters)
					}
				}
				if pushHandler != nil {
					pushGroup := protected.Group("/push")
					{
						pushGroup.POST("/register-token", pushHandler.RegisterToken)
						pushGroup.DELETE("/token", pushHandler.UnregisterToken)
					}
				}
				if playHandler != nil {
					playGroup := protected.Group("/play")
					{
						playGroup.POST("/film-exchanges", playHandler.CreateFilmExchange)
						playGroup.POST("/film-exchanges/:id/accept", playHandler.AcceptFilmExchange)
						playGroup.POST("/same-moments", playHandler.CreateSameMoment)
						playGroup.POST("/same-moments/:id/respond", playHandler.RespondSameMoment)
						playGroup.POST("/paper-boxes", playHandler.CreatePaperBox)
						playGroup.POST("/paper-boxes/:id/draw", playHandler.DrawPaperSheet)
						playGroup.POST("/delayed-letters", playHandler.CreateDelayedLetter)
						playGroup.GET("/delayed-letters", playHandler.ListDelayedLetters)
					}
				}
			}
		}
	}

	return router
}

func NewHTTPServer(cfg config.AppConfig, handler http.Handler) *http.Server {
	return &http.Server{
		Addr:              cfg.HTTPAddress,
		Handler:           handler,
		ReadHeaderTimeout: cfg.HTTPReadHeaderTimeout,
		ReadTimeout:       cfg.HTTPReadTimeout,
		WriteTimeout:      cfg.HTTPWriteTimeout,
		IdleTimeout:       cfg.HTTPIdleTimeout,
	}
}

func NowUTC() time.Time {
	return time.Now().UTC()
}
