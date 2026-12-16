package config

import (
	"os"
	"path/filepath"
	"testing"
)

func TestLoadFromYAMLAndEnvOverrides(t *testing.T) {
	dir := t.TempDir()
	cfgPath := filepath.Join(dir, "config.yaml")
	yamlContent := `
appName: luminous
environment: staging
version: 0.2.0
httpAddress: 127.0.0.1:9090
publicBaseURL: https://dev-api.shiverlight.date
rateLimitPerMinute: 60
database:
  host: db-host
  port: 5432
  name: luminous_staging
  user: luminous
  password: yaml-password
storage:
  driver: local
  root: /tmp/luminous-test-storage
`
	if err := os.WriteFile(cfgPath, []byte(yamlContent), 0o600); err != nil {
		t.Fatalf("write yaml: %v", err)
	}

	t.Setenv("DB_PASSWORD", "env-secret-pw")
	t.Setenv("HTTP_ADDR", "0.0.0.0:18080")

	cfg, err := Load(cfgPath)
	if err != nil {
		t.Fatalf("Load failed: %v", err)
	}

	if cfg.Environment != "staging" {
		t.Fatalf("expected environment staging, got %q", cfg.Environment)
	}
	if cfg.Database.Password != "env-secret-pw" {
		t.Fatalf("expected env DB password override, got %q", cfg.Database.Password)
	}
	if cfg.HTTPAddress != "0.0.0.0:18080" {
		t.Fatalf("expected HTTP_ADDR override 0.0.0.0:18080, got %q", cfg.HTTPAddress)
	}
}

func TestValidateRejectsInvalidConfig(t *testing.T) {
	cfg := Default()
	cfg.Environment = "invalid"
	if err := cfg.Validate(); err == nil {
		t.Fatal("expected invalid environment to fail validation")
	}

	cfg = Default()
	cfg.Database.Password = ""
	if err := cfg.Validate(); err == nil {
		t.Fatal("expected empty database password to fail validation")
	}

	cfg = Default()
	cfg.Database.Password = "pw"
	cfg.Storage.Driver = "unknown"
	if err := cfg.Validate(); err == nil {
		t.Fatal("expected unknown storage driver to fail validation")
	}
}

func TestProductionRequiresPasswordAndPublicURL(t *testing.T) {
	cfg := Default()
	cfg.Environment = "production"
	cfg.Database.Password = "strong-pw"
	cfg.PublicBaseURL = "https://api.shiverlight.date"
	cfg.Auth.TokenSecret = "a-real-32-byte-production-secret-key!"
	if err := cfg.Validate(); err != nil {
		t.Fatalf("expected valid production config, got %v", err)
	}

	cfg.PublicBaseURL = ""
	if err := cfg.Validate(); err == nil {
		t.Fatal("expected empty publicBaseURL in production to fail validation")
	}
}

func TestS3StorageDriverValidation(t *testing.T) {
	cfg := Default()
	cfg.Database.Password = "strong-pw"
	cfg.Storage.Driver = "s3"
	if err := cfg.Validate(); err == nil {
		t.Fatal("expected missing S3 credentials to fail validation")
	}

	cfg.Storage.S3Endpoint = "https://r2.example.com"
	cfg.Storage.S3Bucket = "luminous-prod"
	cfg.Storage.S3AccessKeyID = "ak"
	cfg.Storage.S3SecretAccessKey = "sk"
	cfg.Storage.S3UsePathStyle = true
	if err := cfg.Validate(); err != nil {
		t.Fatalf("expected valid S3 config, got %v", err)
	}
}
