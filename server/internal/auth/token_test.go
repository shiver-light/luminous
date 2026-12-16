package auth

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"testing"
	"time"
)

func TestTokenIssueAndVerify(t *testing.T) {
	now := time.Date(2026, 12, 16, 12, 0, 0, 0, time.UTC)
	mgr := NewTokenManager("test-secret-key-32-chars-minimum!", 15*time.Minute, func() time.Time { return now })

	tok, exp, err := mgr.IssueAccessToken("user-1", "dev-1", "sess-1")
	if err != nil {
		t.Fatalf("IssueAccessToken failed: %v", err)
	}
	if !exp.Equal(now.Add(15 * time.Minute)) {
		t.Fatalf("unexpected expiry: %v", exp)
	}

	claims, err := mgr.VerifyAccessToken(tok)
	if err != nil {
		t.Fatalf("VerifyAccessToken failed: %v", err)
	}
	if claims.UserID != "user-1" || claims.DeviceID != "dev-1" || claims.SessionID != "sess-1" {
		t.Fatalf("unexpected claims: %+v", claims)
	}

	// Expired token must fail
	expiredMgr := NewTokenManager("test-secret-key-32-chars-minimum!", 15*time.Minute, func() time.Time { return now.Add(16 * time.Minute) })
	if _, err := expiredMgr.VerifyAccessToken(tok); err == nil {
		t.Fatal("expected expired token to fail verification")
	}

	// Tampered token must fail
	if _, err := mgr.VerifyAccessToken(tok + "tamper"); err == nil {
		t.Fatal("expected tampered token to fail verification")
	}
}

func TestP256PublicKeyAndSignatureVerification(t *testing.T) {
	priv, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatalf("generate P256 key: %v", err)
	}
	spkiBytes, err := x509.MarshalPKIXPublicKey(&priv.PublicKey)
	if err != nil {
		t.Fatalf("marshal SPKI: %v", err)
	}
	pubB64 := base64.StdEncoding.EncodeToString(spkiBytes)

	nonce := "challenge-nonce-12345"
	digest := sha256.Sum256([]byte(nonce))
	sigBytes, err := ecdsa.SignASN1(rand.Reader, priv, digest[:])
	if err != nil {
		t.Fatalf("sign nonce: %v", err)
	}
	sigB64 := base64.StdEncoding.EncodeToString(sigBytes)

	if err := VerifyP256Signature(pubB64, nonce, sigB64); err != nil {
		t.Fatalf("expected valid signature, got %v", err)
	}
	if err := VerifyP256Signature(pubB64, "wrong-nonce", sigB64); err == nil {
		t.Fatal("expected wrong nonce to fail signature verification")
	}
}
