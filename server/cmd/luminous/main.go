package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/luminous-photo/luminous/server/internal/app"
	"github.com/luminous-photo/luminous/server/internal/config"
	"github.com/luminous-photo/luminous/server/internal/database"
	"github.com/luminous-photo/luminous/server/internal/push"
)

func main() {
	if len(os.Args) > 1 && os.Args[1] == "healthcheck" {
		os.Exit(runHealthcheck())
	}
	if len(os.Args) > 2 && os.Args[1] == "push" && os.Args[2] == "test" {
		os.Exit(runPushTest(os.Args[3:]))
	}

	cfg, err := config.Load(os.Getenv("APP_CONFIG_PATH"))
	if err != nil {
		fmt.Fprintf(os.Stderr, "failed to load config: %v\n", err)
		os.Exit(1)
	}

	rootCtx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()

	application, err := app.Build(rootCtx, cfg)
	if err != nil {
		fmt.Fprintf(os.Stderr, "failed to initialize server: %v\n", err)
		os.Exit(1)
	}
	defer application.Close()

	errCh := make(chan error, 1)
	go func() {
		application.Logger.Info("server_starting",
			slog.String("service", cfg.AppName),
			slog.String("env", cfg.Environment),
			slog.String("version", cfg.Version),
			slog.String("addr", cfg.HTTPAddress),
		)
		if err := application.Server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errCh <- err
		}
		close(errCh)
	}()

	select {
	case <-rootCtx.Done():
		application.Logger.Info("shutdown_signal_received")
	case err := <-errCh:
		if err != nil {
			application.Logger.Error("server_error", slog.String("error", err.Error()))
			os.Exit(1)
		}
	}

	shutdownCtx, cancel := context.WithTimeout(context.Background(), cfg.ShutdownTimeout)
	defer cancel()
	if err := application.Server.Shutdown(shutdownCtx); err != nil {
		application.Logger.Error("graceful_shutdown_failed", slog.String("error", err.Error()))
		os.Exit(1)
	}
	application.Logger.Info("server_stopped")
}

func runHealthcheck() int {
	client := &http.Client{Timeout: 3 * time.Second}
	resp, err := client.Get("http://127.0.0.1:8080/health")
	if err != nil {
		return 1
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return 1
	}
	return 0
}

func runPushTest(args []string) int {
	fs := flag.NewFlagSet("push test", flag.ContinueOnError)
	userID := fs.String("user-id", "", "recipient user UUID")
	platform := fs.String("platform", "", "optional platform filter: ios or android")
	eventType := fs.String("event", push.EventPartnerCaptured, "event type")
	if err := fs.Parse(args); err != nil {
		return 2
	}
	if *userID == "" {
		fmt.Fprintln(os.Stderr, "--user-id is required")
		return 2
	}
	cfg, err := config.Load(os.Getenv("APP_CONFIG_PATH"))
	if err != nil {
		fmt.Fprintf(os.Stderr, "failed to load config: %v\n", err)
		return 1
	}
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()

	db, err := database.Connect(ctx, cfg.Database)
	if err != nil {
		fmt.Fprintf(os.Stderr, "failed to connect database: %v\n", err)
		return 1
	}
	defer db.Close()

	logger := app.NewLogger(cfg.Logging)
	store := push.NewGormStore(db.Gorm)
	svc := push.NewService(cfg.Push, store, logger, nil)
	if err := svc.SendDirectTest(ctx, *userID, *platform, *eventType); err != nil {
		fmt.Fprintf(os.Stderr, "push test failed: %v\n", err)
		return 1
	}
	fmt.Println("push test dispatched successfully")
	return 0
}
