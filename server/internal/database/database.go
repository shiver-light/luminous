package database

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"time"

	"github.com/luminous-photo/luminous/server/internal/config"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

type MigrationState struct {
	Version int  `json:"version"`
	Dirty   bool `json:"dirty"`
}

type DB struct {
	Gorm *gorm.DB
	SQL  *sql.DB
}

func Connect(ctx context.Context, cfg config.DatabaseConfig) (*DB, error) {
	var lastErr error
	for attempt := 1; attempt <= 5; attempt++ {
		if err := ctx.Err(); err != nil {
			return nil, err
		}
		gormDB, err := gorm.Open(postgres.Open(cfg.DSN()), &gorm.Config{
			Logger: logger.Default.LogMode(logger.Silent),
			NowFunc: func() time.Time {
				return time.Now().UTC()
			},
		})
		if err == nil {
			sqlDB, sqlErr := gormDB.DB()
			if sqlErr == nil {
				sqlDB.SetMaxOpenConns(cfg.MaxOpenConns)
				sqlDB.SetMaxIdleConns(cfg.MaxIdleConns)
				sqlDB.SetConnMaxLifetime(cfg.ConnMaxLifetime)
				pingCtx, cancel := context.WithTimeout(ctx, 3*time.Second)
				pingErr := sqlDB.PingContext(pingCtx)
				cancel()
				if pingErr == nil {
					return &DB{Gorm: gormDB, SQL: sqlDB}, nil
				}
				_ = sqlDB.Close()
				err = pingErr
			} else {
				err = sqlErr
			}
		}
		lastErr = err
		select {
		case <-ctx.Done():
			return nil, ctx.Err()
		case <-time.After(time.Duration(attempt) * time.Second):
		}
	}
	return nil, fmt.Errorf("connect postgres after retries: %w", lastErr)
}

func (d *DB) Ping(ctx context.Context) error {
	if d == nil || d.SQL == nil {
		return errors.New("database not initialized")
	}
	return d.SQL.PingContext(ctx)
}

func (d *DB) CheckMigrationReady(ctx context.Context) (MigrationState, error) {
	if d == nil || d.SQL == nil {
		return MigrationState{}, errors.New("database not initialized")
	}
	var state MigrationState
	err := d.SQL.QueryRowContext(
		ctx,
		`SELECT version, dirty FROM schema_migrations ORDER BY version DESC LIMIT 1`,
	).Scan(&state.Version, &state.Dirty)
	if err != nil {
		return MigrationState{}, err
	}
	if state.Dirty || state.Version < 1 {
		return state, fmt.Errorf("migration not ready (version=%d dirty=%v)", state.Version, state.Dirty)
	}
	var exists bool
	if err := d.SQL.QueryRowContext(
		ctx,
		`SELECT EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'system_metadata')`,
	).Scan(&exists); err != nil {
		return state, err
	}
	if !exists {
		return state, errors.New("system_metadata table missing")
	}
	return state, nil
}

func (d *DB) Close() error {
	if d == nil || d.SQL == nil {
		return nil
	}
	return d.SQL.Close()
}
