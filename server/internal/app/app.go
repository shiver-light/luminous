package app

import (
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"strings"

	"github.com/luminous-photo/luminous/server/internal/album"
	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/config"
	"github.com/luminous-photo/luminous/server/internal/database"
	"github.com/luminous-photo/luminous/server/internal/extendedplay"
	"github.com/luminous-photo/luminous/server/internal/health"
	"github.com/luminous-photo/luminous/server/internal/httpserver"
	"github.com/luminous-photo/luminous/server/internal/pairing"
	"github.com/luminous-photo/luminous/server/internal/photosync"
	"github.com/luminous-photo/luminous/server/internal/push"
	"github.com/luminous-photo/luminous/server/internal/session"
	"github.com/luminous-photo/luminous/server/internal/storage"
	"github.com/luminous-photo/luminous/server/internal/version"
)

type Application struct {
	Config      config.AppConfig
	Logger      *slog.Logger
	DB          *database.DB
	Store       storage.Storage
	Server      *http.Server
	PushService *push.Service
	PushWorker  *push.Worker
}

func NewLogger(cfg config.LoggingConfig) *slog.Logger {
	var level slog.Level
	switch strings.ToLower(cfg.Level) {
	case "debug":
		level = slog.LevelDebug
	case "warn":
		level = slog.LevelWarn
	case "error":
		level = slog.LevelError
	default:
		level = slog.LevelInfo
	}
	opts := &slog.HandlerOptions{Level: level}
	if strings.ToLower(cfg.Format) == "text" {
		return slog.New(slog.NewTextHandler(os.Stdout, opts))
	}
	return slog.New(slog.NewJSONHandler(os.Stdout, opts))
}

func Build(ctx context.Context, cfg config.AppConfig) (*Application, error) {
	logger := NewLogger(cfg.Logging)

	db, err := database.Connect(ctx, cfg.Database)
	if err != nil {
		return nil, err
	}

	var store storage.Storage
	switch strings.ToLower(cfg.Storage.Driver) {
	case "local", "":
		store, err = storage.NewLocalStorage(cfg.Storage.Root, cfg.Storage.MaxFileSizeBytes)
		if err != nil {
			_ = db.Close()
			return nil, err
		}
	case "s3":
		store, err = storage.NewS3Storage(storage.S3Config{
			Endpoint:         cfg.Storage.S3Endpoint,
			Region:           cfg.Storage.S3Region,
			Bucket:           cfg.Storage.S3Bucket,
			AccessKeyID:      cfg.Storage.S3AccessKeyID,
			SecretAccessKey:  cfg.Storage.S3SecretAccessKey,
			UsePathStyle:     cfg.Storage.S3UsePathStyle,
			MaxFileSizeBytes: cfg.Storage.MaxFileSizeBytes,
		})
		if err != nil {
			_ = db.Close()
			return nil, err
		}
	default:
		_ = db.Close()
		return nil, errors.New("unsupported storage driver")
	}

	checker := health.DefaultReadinessChecker{DB: db, Storage: store}
	healthHandler := health.NewHandler(cfg.AppName, checker, logger)
	versionHandler := version.NewHandler(cfg.AppName, cfg.Version, httpserver.NowUTC)

	tokenManager := auth.NewTokenManager(cfg.Auth.TokenSecret, cfg.Auth.AccessTokenTTL, httpserver.NowUTC)
	authStore := auth.NewGormStore(db.Gorm)
	authHandler := auth.NewHandler(authStore, tokenManager, cfg.Auth.RefreshTokenTTL, cfg.Auth.ChallengeTTL, httpserver.NowUTC)

	pairingStore := pairing.NewGormStore(db.Gorm)
	pairingHandler := pairing.NewHandler(pairingStore, cfg.Auth.InviteTTL, httpserver.NowUTC)

	sessionStore := session.NewGormStore(db.Gorm)
	sessionHandler := session.NewHandler(sessionStore, httpserver.NowUTC)
	togetherSvc := session.NewTogetherServiceWithDB(db.Gorm, httpserver.NowUTC)
	sessionHandler.Together = session.NewTogetherHandler(togetherSvc, func(ctx context.Context, userID string) (string, string, string, bool) {
		p, err := pairingStore.GetCurrentForUser(ctx, userID, httpserver.NowUTC())
		if err != nil || p == nil || p.Status != "active" || p.UserBID == nil {
			return "", "", "", false
		}
		return p.ID, p.UserAID, *p.UserBID, true
	})

	photoSyncStore := photosync.NewGormStore(db.Gorm)
	photoSyncStore.SetTogetherResolver(togetherSvc.ResolveSessionAccess)
	photoSyncHandler := photosync.NewHandler(photoSyncStore, store, cfg.Storage.MaxFileSizeBytes, httpserver.NowUTC)

	pushStore := push.NewGormStore(db.Gorm)
	pushHandler := push.NewHandler(pushStore, httpserver.NowUTC)
	pushService := push.NewService(cfg.Push, pushStore, logger, httpserver.NowUTC)
	pushWorker := push.NewWorker(pushService)
	pushWorker.Start(ctx)

	pairingHandler.SetDispatcher(pushService)
	sessionHandler.Together.SetDispatcher(pushService)
	photoSyncHandler.SetDispatcher(pushService, togetherSvc.LookupSessionMeta)

	albumStore := album.NewGormStore(db.Gorm)
	albumStore.SetTogetherResolver(togetherSvc.ResolveSessionAccess)
	albumHandler := album.NewHandler(albumStore, pushService, httpserver.NowUTC)

	playStore := extendedplay.NewGormStore(db.Gorm)
	playHandler := extendedplay.NewHandler(playStore, httpserver.NowUTC)

	router := httpserver.NewRouter(cfg, logger, healthHandler, versionHandler, authHandler, pairingHandler, sessionHandler, photoSyncHandler, albumHandler, pushHandler, playHandler, tokenManager)
	srv := httpserver.NewHTTPServer(cfg, router)

	return &Application{
		Config:      cfg,
		Logger:      logger,
		DB:          db,
		Store:       store,
		Server:      srv,
		PushService: pushService,
		PushWorker:  pushWorker,
	}, nil
}

func (a *Application) Close() {
	if a.PushWorker != nil {
		a.PushWorker.Stop()
	}
	if a.DB != nil {
		_ = a.DB.Close()
	}
}
