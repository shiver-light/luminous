package push

import (
	"fmt"
	"os"
	"strings"
	"time"
)

type APNsConfig struct {
	Enabled        bool          `yaml:"enabled"`
	KeyID          string        `yaml:"keyID"`
	TeamID         string        `yaml:"teamID"`
	BundleID       string        `yaml:"bundleID"`
	PrivateKeyPath string        `yaml:"privateKeyPath"`
	SandboxURL     string        `yaml:"sandboxURL"`
	ProductionURL  string        `yaml:"productionURL"`
	RequestTimeout time.Duration `yaml:"requestTimeout"`
}

type JPushConfig struct {
	Enabled        bool          `yaml:"enabled"`
	AppKey         string        `yaml:"appKey"`
	MasterSecret   string        `yaml:"masterSecret"`
	Endpoint       string        `yaml:"endpoint"`
	RequestTimeout time.Duration `yaml:"requestTimeout"`
}

type Config struct {
	Enabled        bool          `yaml:"enabled"`
	WorkerEnabled  bool          `yaml:"workerEnabled"`
	WorkerInterval time.Duration `yaml:"workerInterval"`
	MaxRetries     int           `yaml:"maxRetries"`
	APNs           APNsConfig    `yaml:"apns"`
	JPush          JPushConfig   `yaml:"jpush"`
}

func DefaultConfig() Config {
	return Config{
		Enabled:        false,
		WorkerEnabled:  true,
		WorkerInterval: 2 * time.Second,
		MaxRetries:     4,
		APNs: APNsConfig{
			Enabled:        false,
			SandboxURL:     "https://api.sandbox.push.apple.com",
			ProductionURL:  "https://api.push.apple.com",
			RequestTimeout: 10 * time.Second,
		},
		JPush: JPushConfig{
			Enabled:        false,
			Endpoint:       "https://api.jpush.cn/v3/push",
			RequestTimeout: 10 * time.Second,
		},
	}
}

func (c APNsConfig) Validate() []string {
	if !c.Enabled {
		return nil
	}
	var missing []string
	if strings.TrimSpace(c.KeyID) == "" {
		missing = append(missing, "APNS_KEY_ID")
	}
	if strings.TrimSpace(c.TeamID) == "" {
		missing = append(missing, "APNS_TEAM_ID")
	}
	if strings.TrimSpace(c.BundleID) == "" {
		missing = append(missing, "APNS_BUNDLE_ID")
	}
	if strings.TrimSpace(c.PrivateKeyPath) == "" {
		missing = append(missing, "APNS_PRIVATE_KEY_PATH")
	} else if _, err := os.Stat(c.PrivateKeyPath); err != nil {
		missing = append(missing, fmt.Sprintf("APNS_PRIVATE_KEY_PATH(unreadable:%v)", err))
	}
	return missing
}

func (c JPushConfig) Validate() []string {
	if !c.Enabled {
		return nil
	}
	var missing []string
	if strings.TrimSpace(c.AppKey) == "" {
		missing = append(missing, "JPUSH_APP_KEY")
	}
	if strings.TrimSpace(c.MasterSecret) == "" {
		missing = append(missing, "JPUSH_MASTER_SECRET")
	}
	return missing
}

func MaskValue(v string) string {
	trimmed := strings.TrimSpace(v)
	if trimmed == "" {
		return "<empty>"
	}
	if len(trimmed) <= 4 {
		return "****"
	}
	return trimmed[:2] + "..." + trimmed[len(trimmed)-2:]
}
