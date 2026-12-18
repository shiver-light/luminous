package config

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"gopkg.in/yaml.v3"
	"github.com/luminous-photo/luminous/server/internal/push"
)

type DatabaseConfig struct {
	Host            string        `yaml:"host"`
	Port            int           `yaml:"port"`
	Name            string        `yaml:"name"`
	User            string        `yaml:"user"`
	Password        string        `yaml:"password"`
	SSLMode         string        `yaml:"sslMode"`
	MaxOpenConns    int           `yaml:"maxOpenConns"`
	MaxIdleConns    int           `yaml:"maxIdleConns"`
	ConnMaxLifetime time.Duration `yaml:"connMaxLifetime"`
}

func (d DatabaseConfig) DSN() string {
	ssl := d.SSLMode
	if ssl == "" {
		ssl = "disable"
	}
	return fmt.Sprintf(
		"host=%s port=%d user=%s password=%s dbname=%s sslmode=%s TimeZone=UTC",
		d.Host, d.Port, d.User, d.Password, d.Name, ssl,
	)
}

type StorageConfig struct {
	Driver           string `yaml:"driver"`
	Root             string `yaml:"root"`
	MaxFileSizeBytes int64  `yaml:"maxFileSizeBytes"`
	S3Endpoint       string `yaml:"s3Endpoint"`
	S3Region         string `yaml:"s3Region"`
	S3Bucket         string `yaml:"s3Bucket"`
	S3AccessKeyID    string `yaml:"s3AccessKeyID"`
	S3SecretAccessKey string `yaml:"s3SecretAccessKey"`
	S3UsePathStyle   bool   `yaml:"s3UsePathStyle"`
}

type LoggingConfig struct {
	Level  string `yaml:"level"`
	Format string `yaml:"format"`
}

type AuthConfig struct {
	TokenSecret     string        `yaml:"tokenSecret"`
	AccessTokenTTL  time.Duration `yaml:"accessTokenTTL"`
	RefreshTokenTTL time.Duration `yaml:"refreshTokenTTL"`
	ChallengeTTL    time.Duration `yaml:"challengeTTL"`
	InviteTTL       time.Duration `yaml:"inviteTTL"`
}

type AppConfig struct {
	AppName               string        `yaml:"appName"`
	Environment           string        `yaml:"environment"`
	Version               string        `yaml:"version"`
	HTTPAddress           string        `yaml:"httpAddress"`
	HTTPReadHeaderTimeout time.Duration `yaml:"httpReadHeaderTimeout"`
	HTTPReadTimeout       time.Duration `yaml:"httpReadTimeout"`
	HTTPWriteTimeout      time.Duration `yaml:"httpWriteTimeout"`
	HTTPIdleTimeout       time.Duration `yaml:"httpIdleTimeout"`
	ShutdownTimeout       time.Duration `yaml:"shutdownTimeout"`
	PublicBaseURL         string        `yaml:"publicBaseURL"`
	TrustedProxies        []string      `yaml:"trustedProxies"`
	RateLimitPerMinute    int           `yaml:"rateLimitPerMinute"`
	MaxBodyBytes          int64         `yaml:"maxBodyBytes"`
	Database              DatabaseConfig `yaml:"database"`
	Storage               StorageConfig  `yaml:"storage"`
	Logging               LoggingConfig  `yaml:"logging"`
	Auth                  AuthConfig     `yaml:"auth"`
	Push                  push.Config    `yaml:"push"`
}

func Default() AppConfig {
	return AppConfig{
		AppName:               "luminous",
		Environment:           "development",
		Version:               "0.1.0",
		HTTPAddress:           "0.0.0.0:8080",
		HTTPReadHeaderTimeout: 5 * time.Second,
		HTTPReadTimeout:       60 * time.Second,
		HTTPWriteTimeout:      60 * time.Second,
		HTTPIdleTimeout:       60 * time.Second,
		ShutdownTimeout:       10 * time.Second,
		PublicBaseURL:         "http://127.0.0.1:8080",
		TrustedProxies:        nil,
		RateLimitPerMinute:    120,
		MaxBodyBytes:          1 << 20,
		Database: DatabaseConfig{
			Host:            "postgres",
			Port:            5432,
			Name:            "luminous",
			User:            "luminous",
			SSLMode:         "disable",
			MaxOpenConns:    20,
			MaxIdleConns:    5,
			ConnMaxLifetime: 30 * time.Minute,
		},
		Storage: StorageConfig{
			Driver:           "local",
			Root:             "/data/photos",
			MaxFileSizeBytes: 25 << 20,
		},
		Logging: LoggingConfig{
			Level:  "info",
			Format: "json",
		},
		Auth: AuthConfig{
			TokenSecret:     "luminous-dev-token-secret-change-in-prod",
			AccessTokenTTL:  15 * time.Minute,
			RefreshTokenTTL: 30 * 24 * time.Hour,
			ChallengeTTL:    5 * time.Minute,
			InviteTTL:       24 * time.Hour,
		},
		Push: push.DefaultConfig(),
	}
}

// Load resolves configuration with precedence: Environment > YAML > Safe Defaults.
func Load(configPath string) (AppConfig, error) {
	cfg := Default()

	env := strings.TrimSpace(os.Getenv("APP_ENV"))
	if configPath == "" {
		if env == "" {
			env = "development"
		}
		candidate := filepath.Join("configs", env+".yaml")
		if _, err := os.Stat(candidate); err == nil {
			configPath = candidate
		}
	}

	if configPath != "" {
		data, err := os.ReadFile(configPath)
		if err != nil {
			return cfg, fmt.Errorf("read config %s: %w", configPath, err)
		}
		if err := yaml.Unmarshal(data, &cfg); err != nil {
			return cfg, fmt.Errorf("parse config %s: %w", configPath, err)
		}
	}

	applyEnvOverrides(&cfg)
	if err := cfg.Validate(); err != nil {
		return cfg, err
	}
	return cfg, nil
}

func (c AppConfig) Validate() error {
	if strings.TrimSpace(c.AppName) == "" {
		return errors.New("appName must not be empty")
	}
	switch c.Environment {
	case "development", "staging", "production", "test":
	default:
		return fmt.Errorf("unsupported environment: %q", c.Environment)
	}
	if strings.TrimSpace(c.HTTPAddress) == "" {
		return errors.New("httpAddress must not be empty")
	}
	if c.Environment != "test" && strings.TrimSpace(c.Database.Password) == "" {
		return errors.New("DB_PASSWORD must be configured")
	}
	if c.Database.Port <= 0 || c.Database.Port > 65535 {
		return fmt.Errorf("invalid database port: %d", c.Database.Port)
	}
	if strings.TrimSpace(c.Storage.Root) == "" && c.Storage.Driver == "local" {
		return errors.New("storage.root must not be empty for local driver")
	}
	switch c.Storage.Driver {
	case "local":
	case "s3":
		if strings.TrimSpace(c.Storage.S3Endpoint) == "" || strings.TrimSpace(c.Storage.S3Bucket) == "" ||
			strings.TrimSpace(c.Storage.S3AccessKeyID) == "" || strings.TrimSpace(c.Storage.S3SecretAccessKey) == "" {
			return errors.New("S3_ENDPOINT, S3_BUCKET, S3_ACCESS_KEY_ID, and S3_SECRET_ACCESS_KEY are required for s3 driver")
		}
	default:
		return fmt.Errorf("unsupported storage driver: %q", c.Storage.Driver)
	}
	if c.Environment == "production" && strings.TrimSpace(c.PublicBaseURL) == "" {
		return errors.New("publicBaseURL must be configured in production")
	}
	if c.Environment == "production" && (len(strings.TrimSpace(c.Auth.TokenSecret)) < 32 || strings.Contains(c.Auth.TokenSecret, "change-in-prod")) {
		return errors.New("AUTH_TOKEN_SECRET must be at least 32 characters in production")
	}
	return nil
}

func applyEnvOverrides(c *AppConfig) {
	overrideStr(&c.AppName, "APP_NAME")
	overrideStr(&c.Environment, "APP_ENV")
	overrideStr(&c.Version, "APP_VERSION")
	overrideStr(&c.HTTPAddress, "HTTP_ADDR")
	overrideStr(&c.PublicBaseURL, "PUBLIC_BASE_URL")
	overrideDur(&c.HTTPReadHeaderTimeout, "HTTP_READ_HEADER_TIMEOUT")
	overrideDur(&c.HTTPReadTimeout, "HTTP_READ_TIMEOUT")
	overrideDur(&c.HTTPWriteTimeout, "HTTP_WRITE_TIMEOUT")
	overrideDur(&c.HTTPIdleTimeout, "HTTP_IDLE_TIMEOUT")
	overrideDur(&c.ShutdownTimeout, "SHUTDOWN_TIMEOUT")

	overrideStr(&c.Database.Host, "DB_HOST")
	overrideInt(&c.Database.Port, "DB_PORT")
	overrideStr(&c.Database.Name, "DB_NAME")
	overrideStr(&c.Database.User, "DB_USER")
	overrideStr(&c.Database.Password, "DB_PASSWORD")
	overrideStr(&c.Database.SSLMode, "DB_SSL_MODE")
	overrideInt(&c.Database.MaxOpenConns, "DB_MAX_OPEN_CONNS")
	overrideInt(&c.Database.MaxIdleConns, "DB_MAX_IDLE_CONNS")
	overrideDur(&c.Database.ConnMaxLifetime, "DB_CONN_MAX_LIFETIME")

	overrideStr(&c.Storage.Driver, "STORAGE_DRIVER")
	overrideStr(&c.Storage.Root, "STORAGE_ROOT")
	overrideStr(&c.Storage.S3Endpoint, "S3_ENDPOINT")
	overrideStr(&c.Storage.S3Region, "S3_REGION")
	overrideStr(&c.Storage.S3Bucket, "S3_BUCKET")
	overrideStr(&c.Storage.S3AccessKeyID, "S3_ACCESS_KEY_ID")
	overrideStr(&c.Storage.S3SecretAccessKey, "S3_SECRET_ACCESS_KEY")
	if v := strings.TrimSpace(os.Getenv("S3_USE_PATH_STYLE")); v != "" {
		c.Storage.S3UsePathStyle = strings.EqualFold(v, "true") || v == "1"
	}
	if v := strings.TrimSpace(os.Getenv("STORAGE_MAX_FILE_SIZE_BYTES")); v != "" {
		if n, err := strconv.ParseInt(v, 10, 64); err == nil && n > 0 {
			c.Storage.MaxFileSizeBytes = n
		}
	}

	overrideStr(&c.Logging.Level, "LOG_LEVEL")
	overrideStr(&c.Logging.Format, "LOG_FORMAT")
	if v := strings.TrimSpace(os.Getenv("TRUSTED_PROXIES")); v != "" {
		parts := strings.Split(v, ",")
		proxies := make([]string, 0, len(parts))
		for _, p := range parts {
			if trimmed := strings.TrimSpace(p); trimmed != "" {
				proxies = append(proxies, trimmed)
			}
		}
		c.TrustedProxies = proxies
	}
	overrideInt(&c.RateLimitPerMinute, "RATE_LIMIT_PER_MINUTE")

	overrideStr(&c.Auth.TokenSecret, "AUTH_TOKEN_SECRET")
	overrideDur(&c.Auth.AccessTokenTTL, "AUTH_ACCESS_TOKEN_TTL")
	overrideDur(&c.Auth.RefreshTokenTTL, "AUTH_REFRESH_TOKEN_TTL")
	overrideDur(&c.Auth.ChallengeTTL, "AUTH_CHALLENGE_TTL")
	overrideDur(&c.Auth.InviteTTL, "AUTH_INVITE_TTL")

	overrideBool(&c.Push.Enabled, "PUSH_ENABLED")
	overrideBool(&c.Push.WorkerEnabled, "PUSH_WORKER_ENABLED")
	overrideDur(&c.Push.WorkerInterval, "PUSH_WORKER_INTERVAL")
	overrideInt(&c.Push.MaxRetries, "PUSH_MAX_RETRIES")

	overrideBool(&c.Push.APNs.Enabled, "APNS_ENABLED")
	overrideStr(&c.Push.APNs.KeyID, "APNS_KEY_ID")
	overrideStr(&c.Push.APNs.TeamID, "APNS_TEAM_ID")
	overrideStr(&c.Push.APNs.BundleID, "APNS_BUNDLE_ID")
	overrideStr(&c.Push.APNs.PrivateKeyPath, "APNS_PRIVATE_KEY_PATH")
	overrideStr(&c.Push.APNs.SandboxURL, "APNS_SANDBOX_URL")
	overrideStr(&c.Push.APNs.ProductionURL, "APNS_PRODUCTION_URL")

	overrideBool(&c.Push.JPush.Enabled, "JPUSH_ENABLED")
	overrideStr(&c.Push.JPush.AppKey, "JPUSH_APP_KEY")
	overrideStr(&c.Push.JPush.MasterSecret, "JPUSH_MASTER_SECRET")
	overrideStr(&c.Push.JPush.Endpoint, "JPUSH_ENDPOINT")
}

func overrideBool(target *bool, key string) {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		*target = strings.EqualFold(v, "true") || v == "1"
	}
}

func overrideStr(target *string, key string) {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		*target = v
	}
}

func overrideInt(target *int, key string) {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		if n, err := strconv.Atoi(v); err == nil {
			*target = n
		}
	}
}

func overrideDur(target *time.Duration, key string) {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		if d, err := time.ParseDuration(v); err == nil {
			*target = d
		}
	}
}
