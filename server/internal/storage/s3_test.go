package storage

import (
	"bytes"
	"context"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"
)

func TestS3StoragePutGetExistsDeleteAndPresign(t *testing.T) {
	var mu sync.Mutex
	objects := map[string][]byte{}
	var seenAuthHeaders []string

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		mu.Lock()
		defer mu.Unlock()
		seenAuthHeaders = append(seenAuthHeaders, r.Header.Get("Authorization"))
		key := strings.TrimPrefix(r.URL.Path, "/luminous-photos/")
		switch r.Method {
		case http.MethodPut:
			data, _ := io.ReadAll(r.Body)
			objects[key] = data
			w.WriteHeader(http.StatusOK)
		case http.MethodGet:
			data, ok := objects[key]
			if !ok {
				w.WriteHeader(http.StatusNotFound)
				return
			}
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write(data)
		case http.MethodHead:
			if _, ok := objects[key]; !ok {
				w.WriteHeader(http.StatusNotFound)
				return
			}
			w.WriteHeader(http.StatusOK)
		case http.MethodDelete:
			delete(objects, key)
			w.WriteHeader(http.StatusNoContent)
		default:
			w.WriteHeader(http.StatusMethodNotAllowed)
		}
	}))
	defer srv.Close()

	store, err := NewS3Storage(S3Config{
		Endpoint:         srv.URL,
		Region:           "auto",
		Bucket:           "luminous-photos",
		AccessKeyID:      "AKIAEXAMPLE",
		SecretAccessKey:  "secret-example-key",
		UsePathStyle:     true,
		MaxFileSizeBytes: 1024,
		HTTPClient:       srv.Client(),
		Now:              func() time.Time { return time.Date(2026, 12, 16, 8, 0, 0, 0, time.UTC) },
	})
	if err != nil {
		t.Fatalf("NewS3Storage: %v", err)
	}

	ctx := context.Background()
	payload := []byte("encrypted-polaroid-bytes")
	if err := store.Put(ctx, "2026/12/photo.bin", bytes.NewReader(payload), int64(len(payload))); err != nil {
		t.Fatalf("Put: %v", err)
	}

	ok, err := store.Exists(ctx, "2026/12/photo.bin")
	if err != nil || !ok {
		t.Fatalf("Exists expected true, got ok=%v err=%v", ok, err)
	}

	rc, err := store.Get(ctx, "2026/12/photo.bin")
	if err != nil {
		t.Fatalf("Get: %v", err)
	}
	got, _ := io.ReadAll(rc)
	_ = rc.Close()
	if !bytes.Equal(got, payload) {
		t.Fatalf("Get mismatch: got %q", got)
	}

	getURL, err := store.PresignGetURL(ctx, "2026/12/photo.bin", 300)
	if err != nil {
		t.Fatalf("PresignGetURL: %v", err)
	}
	if !strings.Contains(getURL, "X-Amz-Algorithm=AWS4-HMAC-SHA256") || !strings.Contains(getURL, "X-Amz-Signature=") {
		t.Fatalf("unexpected presigned get URL: %q", getURL)
	}

	putURL, err := store.PresignPutURL(ctx, "2026/12/photo2.bin", 300)
	if err != nil {
		t.Fatalf("PresignPutURL: %v", err)
	}
	if !strings.Contains(putURL, "X-Amz-Expires=300") {
		t.Fatalf("unexpected presigned put URL: %q", putURL)
	}

	if err := store.Delete(ctx, "2026/12/photo.bin"); err != nil {
		t.Fatalf("Delete: %v", err)
	}
	ok, err = store.Exists(ctx, "2026/12/photo.bin")
	if err != nil || ok {
		t.Fatalf("Exists after Delete expected false, got ok=%v err=%v", ok, err)
	}
	if _, err := store.Get(ctx, "2026/12/photo.bin"); !errors.Is(err, ErrNotFound) {
		t.Fatalf("expected ErrNotFound after delete, got %v", err)
	}

	for _, hdr := range seenAuthHeaders {
		if !strings.HasPrefix(hdr, "AWS4-HMAC-SHA256 Credential=AKIAEXAMPLE/20261216/auto/s3/aws4_request,") {
			t.Fatalf("invalid Authorization header: %q", hdr)
		}
	}
}

func TestS3StorageRejectsInvalidKeysAndOversize(t *testing.T) {
	store, err := NewS3Storage(S3Config{
		Endpoint:         "https://s3.example.com",
		Region:           "us-east-1",
		Bucket:           "bucket",
		AccessKeyID:      "ak",
		SecretAccessKey:  "sk",
		UsePathStyle:     true,
		MaxFileSizeBytes: 4,
	})
	if err != nil {
		t.Fatalf("NewS3Storage: %v", err)
	}

	ctx := context.Background()
	if err := store.Put(ctx, "../escape.bin", strings.NewReader("ok"), 2); !errors.Is(err, ErrInvalidKey) {
		t.Fatalf("expected ErrInvalidKey, got %v", err)
	}
	if err := store.Put(ctx, "valid.bin", strings.NewReader("12345"), 5); !errors.Is(err, ErrFileTooLarge) {
		t.Fatalf("expected ErrFileTooLarge, got %v", err)
	}
}
