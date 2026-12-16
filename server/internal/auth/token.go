package auth

import (
	"crypto/ecdsa"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"
)

var (
	ErrInvalidToken      = errors.New("invalid or expired token")
	ErrInvalidPublicKey  = errors.New("invalid ECDSA P-256 SPKI public key")
	ErrInvalidSignature  = errors.New("invalid device signature")
)

type AccessClaims struct {
	UserID    string `json:"uid"`
	DeviceID  string `json:"did"`
	SessionID string `json:"sid"`
	IssuedAt  int64  `json:"iat"`
	ExpiresAt int64  `json:"exp"`
}

type TokenManager struct {
	secret         []byte
	accessTokenTTL time.Duration
	now            func() time.Time
}

func NewTokenManager(secret string, accessTokenTTL time.Duration, now func() time.Time) *TokenManager {
	if now == nil {
		now = func() time.Time { return time.Now().UTC() }
	}
	if accessTokenTTL <= 0 {
		accessTokenTTL = 15 * time.Minute
	}
	return &TokenManager{
		secret:         []byte(secret),
		accessTokenTTL: accessTokenTTL,
		now:            now,
	}
}

func (m *TokenManager) IssueAccessToken(userID, deviceID, sessionID string) (string, time.Time, error) {
	now := m.now().UTC()
	exp := now.Add(m.accessTokenTTL)
	claims := AccessClaims{
		UserID:    userID,
		DeviceID:  deviceID,
		SessionID: sessionID,
		IssuedAt:  now.Unix(),
		ExpiresAt: exp.Unix(),
	}
	payloadBytes, err := json.Marshal(claims)
	if err != nil {
		return "", time.Time{}, err
	}
	payloadEnc := base64.RawURLEncoding.EncodeToString(payloadBytes)
	sig := m.sign(payloadEnc)
	return payloadEnc + "." + sig, exp, nil
}

func (m *TokenManager) VerifyBearerToken(token string) (string, string, string, error) {
	claims, err := m.VerifyAccessToken(token)
	if err != nil {
		return "", "", "", err
	}
	return claims.UserID, claims.DeviceID, claims.SessionID, nil
}

func (m *TokenManager) VerifyAccessToken(token string) (AccessClaims, error) {
	parts := strings.Split(token, ".")
	if len(parts) != 2 || parts[0] == "" || parts[1] == "" {
		return AccessClaims{}, ErrInvalidToken
	}
	expectedSig := m.sign(parts[0])
	if !hmac.Equal([]byte(parts[1]), []byte(expectedSig)) {
		return AccessClaims{}, ErrInvalidToken
	}
	payloadBytes, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return AccessClaims{}, ErrInvalidToken
	}
	var claims AccessClaims
	if err := json.Unmarshal(payloadBytes, &claims); err != nil {
		return AccessClaims{}, ErrInvalidToken
	}
	if claims.UserID == "" || claims.DeviceID == "" || claims.SessionID == "" {
		return AccessClaims{}, ErrInvalidToken
	}
	if m.now().UTC().Unix() >= claims.ExpiresAt {
		return AccessClaims{}, ErrInvalidToken
	}
	return claims, nil
}

func (m *TokenManager) sign(payload string) string {
	mac := hmac.New(sha256.New, m.secret)
	_, _ = mac.Write([]byte(payload))
	return base64.RawURLEncoding.EncodeToString(mac.Sum(nil))
}

func ValidateP256PublicKeyBase64(b64 string) (*ecdsa.PublicKey, error) {
	raw, err := base64.StdEncoding.DecodeString(strings.TrimSpace(b64))
	if err != nil {
		return nil, ErrInvalidPublicKey
	}
	pubAny, err := x509.ParsePKIXPublicKey(raw)
	if err != nil {
		return nil, ErrInvalidPublicKey
	}
	pub, ok := pubAny.(*ecdsa.PublicKey)
	if !ok || pub.Curve.Params().Name != "P-256" {
		return nil, ErrInvalidPublicKey
	}
	return pub, nil
}

func VerifyP256Signature(pubKeyBase64, nonce, sigBase64 string) error {
	pub, err := ValidateP256PublicKeyBase64(pubKeyBase64)
	if err != nil {
		return err
	}
	sig, err := base64.StdEncoding.DecodeString(strings.TrimSpace(sigBase64))
	if err != nil || len(sig) == 0 {
		return ErrInvalidSignature
	}
	digest := sha256.Sum256([]byte(nonce))
	if !ecdsa.VerifyASN1(pub, digest[:], sig) {
		return ErrInvalidSignature
	}
	return nil
}

func GenerateRandomToken(numBytes int) (string, error) {
	b := make([]byte, numBytes)
	if _, err := rand.Read(b); err != nil {
		return "", err
	}
	return base64.RawURLEncoding.EncodeToString(b), nil
}

func GenerateRandomHex(numBytes int) (string, error) {
	b := make([]byte, numBytes)
	if _, err := rand.Read(b); err != nil {
		return "", err
	}
	return hex.EncodeToString(b), nil
}

func HashToken(token string) string {
	sum := sha256.Sum256([]byte(token))
	return hex.EncodeToString(sum[:])
}

func NewUUIDv4() (string, error) {
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", err
	}
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	return fmt.Sprintf("%08x-%04x-%04x-%04x-%012x",
		b[0:4], b[4:6], b[6:8], b[8:10], b[10:16]), nil
}
