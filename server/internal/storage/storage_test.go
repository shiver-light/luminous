package storage

import (
	"bytes"
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestLocalStoragePutGetExistsDelete(t *testing.T) {
	root := t.TempDir()
	store, err := NewLocalStorage(root, 1024)
	if err != nil {
		t.Fatalf("NewLocalStorage failed: %v", err)
	}

	ctx := context.Background()
	key := "2026/12/sample.txt"
	payload := []byte("luminous-film-frame")

	if err := store.Put(ctx, key, bytes.NewReader(payload), int64(len(payload))); err != nil {
		t.Fatalf("Put failed: %v", err)
	}

	exists, err := store.Exists(ctx, key)
	if err != nil || !exists {
		t.Fatalf("expected exists=true, err=nil; got exists=%v, err=%v", exists, err)
	}

	rc, err := store.Get(ctx, key)
	if err != nil {
		t.Fatalf("Get failed: %v", err)
	}
	got, err := io.ReadAll(rc)
	_ = rc.Close()
	if err != nil {
		t.Fatalf("ReadAll failed: %v", err)
	}
	if !bytes.Equal(got, payload) {
		t.Fatalf("payload mismatch: got %q, want %q", string(got), string(payload))
	}

	if err := store.Delete(ctx, key); err != nil {
		t.Fatalf("Delete failed: %v", err)
	}
	exists, err = store.Exists(ctx, key)
	if err != nil || exists {
		t.Fatalf("expected exists=false after delete; got exists=%v, err=%v", exists, err)
	}
}

func TestLocalStorageRejectsPathTraversalAndSymlinkEscape(t *testing.T) {
	root := t.TempDir()
	outside := t.TempDir()
	outsideFile := filepath.Join(outside, "secret.txt")
	if err := os.WriteFile(outsideFile, []byte("secret"), 0o600); err != nil {
		t.Fatalf("write outside file: %v", err)
	}

	store, err := NewLocalStorage(root, 1024)
	if err != nil {
		t.Fatalf("NewLocalStorage failed: %v", err)
	}

	ctx := context.Background()
	invalidKeys := []string{
		"",
		"../escape.txt",
		"a/../../escape.txt",
		"/etc/passwd",
		`a\b.txt`,
	}
	for _, k := range invalidKeys {
		if err := store.Put(ctx, k, strings.NewReader("x"), 1); !errors.Is(err, ErrInvalidKey) {
			t.Fatalf("Put(%q) expected ErrInvalidKey, got %v", k, err)
		}
		if _, err := store.Get(ctx, k); !errors.Is(err, ErrInvalidKey) {
			t.Fatalf("Get(%q) expected ErrInvalidKey, got %v", k, err)
		}
	}

	symlinkDir := filepath.Join(root, "link")
	if err := os.Symlink(outside, symlinkDir); err == nil {
		if _, err := store.Get(ctx, "link/secret.txt"); !errors.Is(err, ErrInvalidKey) {
			t.Fatalf("expected symlink escape Get to return ErrInvalidKey, got %v", err)
		}
		if err := store.Put(ctx, "link/pwn.txt", strings.NewReader("x"), 1); !errors.Is(err, ErrInvalidKey) {
			t.Fatalf("expected symlink escape Put to return ErrInvalidKey, got %v", err)
		}
	}
}

func TestLocalStorageEnforcesSizeLimitAndCancel(t *testing.T) {
	root := t.TempDir()
	store, err := NewLocalStorage(root, 8)
	if err != nil {
		t.Fatalf("NewLocalStorage failed: %v", err)
	}

	err = store.Put(context.Background(), "big.bin", strings.NewReader("0123456789"), 10)
	if !errors.Is(err, ErrFileTooLarge) {
		t.Fatalf("expected ErrFileTooLarge, got %v", err)
	}

	// Unknown declared size (-1) but stream exceeds maxSizeBytes
	err = store.Put(context.Background(), "stream-big.bin", strings.NewReader("0123456789"), -1)
	if !errors.Is(err, ErrFileTooLarge) {
		t.Fatalf("expected ErrFileTooLarge for oversized stream, got %v", err)
	}

	canceledCtx, cancel := context.WithCancel(context.Background())
	cancel()
	if err := store.Put(canceledCtx, "c.bin", strings.NewReader("ok"), 2); !errors.Is(err, context.Canceled) {
		t.Fatalf("expected context.Canceled, got %v", err)
	}
}

func TestS3StorageStubReturnsNotImplemented(t *testing.T) {
	s3 := &S3Storage{}
	ctx := context.Background()
	if err := s3.Put(ctx, "k", strings.NewReader("x"), 1); !errors.Is(err, ErrNotImplemented) {
		t.Fatalf("expected ErrNotImplemented, got %v", err)
	}
	if _, err := s3.Get(ctx, "k"); !errors.Is(err, ErrNotImplemented) {
		t.Fatalf("expected ErrNotImplemented, got %v", err)
	}
}
