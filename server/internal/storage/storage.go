package storage

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
)

var (
	ErrInvalidKey   = errors.New("invalid storage key")
	ErrNotFound     = errors.New("object not found")
	ErrFileTooLarge = errors.New("file exceeds maximum allowed size")
	ErrNotImplemented = errors.New("storage driver not implemented")
)

type Storage interface {
	Put(ctx context.Context, key string, reader io.Reader, size int64) error
	Get(ctx context.Context, key string) (io.ReadCloser, error)
	Delete(ctx context.Context, key string) error
	Exists(ctx context.Context, key string) (bool, error)
}

// PresignStorage is an optional extension interface for object stores (e.g., S3).
type PresignStorage interface {
	PresignGetURL(ctx context.Context, key string, ttlSeconds int64) (string, error)
	PresignPutURL(ctx context.Context, key string, ttlSeconds int64) (string, error)
}

type LocalStorage struct {
	root         string
	maxSizeBytes int64
}

func NewLocalStorage(root string, maxSizeBytes int64) (*LocalStorage, error) {
	if strings.TrimSpace(root) == "" {
		return nil, errors.New("storage root must not be empty")
	}
	absRoot, err := filepath.Abs(root)
	if err != nil {
		return nil, fmt.Errorf("resolve storage root: %w", err)
	}
	if err := os.MkdirAll(absRoot, 0o750); err != nil {
		return nil, fmt.Errorf("create storage root: %w", err)
	}
	resolvedRoot, err := filepath.EvalSymlinks(absRoot)
	if err != nil {
		return nil, fmt.Errorf("eval storage root symlinks: %w", err)
	}
	if maxSizeBytes <= 0 {
		maxSizeBytes = 25 << 20
	}
	return &LocalStorage{
		root:         resolvedRoot,
		maxSizeBytes: maxSizeBytes,
	}, nil
}

func (s *LocalStorage) Put(ctx context.Context, key string, reader io.Reader, size int64) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	if size > s.maxSizeBytes {
		return ErrFileTooLarge
	}
	target, err := s.resolveSafePath(key)
	if err != nil {
		return err
	}
	parent := filepath.Dir(target)
	if err := os.MkdirAll(parent, 0o750); err != nil {
		return err
	}
	// Re-verify parent has no symlink escape
	resolvedParent, err := filepath.EvalSymlinks(parent)
	if err != nil {
		return err
	}
	if !isWithinRoot(s.root, resolvedParent) {
		return ErrInvalidKey
	}

	tmp, err := os.CreateTemp(resolvedParent, ".tmp-*")
	if err != nil {
		return err
	}
	tmpName := tmp.Name()
	cleanup := func() {
		_ = tmp.Close()
		_ = os.Remove(tmpName)
	}

	limited := io.LimitReader(reader, s.maxSizeBytes+1)
	buf := make([]byte, 32*1024)
	var written int64
	for {
		if err := ctx.Err(); err != nil {
			cleanup()
			return err
		}
		n, readErr := limited.Read(buf)
		if n > 0 {
			written += int64(n)
			if written > s.maxSizeBytes {
				cleanup()
				return ErrFileTooLarge
			}
			if _, writeErr := tmp.Write(buf[:n]); writeErr != nil {
				cleanup()
				return writeErr
			}
		}
		if readErr == io.EOF {
			break
		}
		if readErr != nil {
			cleanup()
			return readErr
		}
	}

	if err := tmp.Chmod(0o640); err != nil {
		cleanup()
		return err
	}
	if err := tmp.Sync(); err != nil {
		cleanup()
		return err
	}
	if err := tmp.Close(); err != nil {
		_ = os.Remove(tmpName)
		return err
	}
	finalTarget := filepath.Join(resolvedParent, filepath.Base(target))
	if err := os.Rename(tmpName, finalTarget); err != nil {
		_ = os.Remove(tmpName)
		return err
	}
	return nil
}

func (s *LocalStorage) Get(ctx context.Context, key string) (io.ReadCloser, error) {
	if err := ctx.Err(); err != nil {
		return nil, err
	}
	target, err := s.resolveExistingPath(key)
	if err != nil {
		return nil, err
	}
	f, err := os.Open(target)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return nil, ErrNotFound
		}
		return nil, err
	}
	return f, nil
}

func (s *LocalStorage) Delete(ctx context.Context, key string) error {
	if err := ctx.Err(); err != nil {
		return err
	}
	target, err := s.resolveExistingPath(key)
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			return nil
		}
		return err
	}
	if err := os.Remove(target); err != nil && !errors.Is(err, os.ErrNotExist) {
		return err
	}
	return nil
}

func (s *LocalStorage) Exists(ctx context.Context, key string) (bool, error) {
	if err := ctx.Err(); err != nil {
		return false, err
	}
	target, err := s.resolveExistingPath(key)
	if err != nil {
		if errors.Is(err, ErrNotFound) {
			return false, nil
		}
		return false, err
	}
	info, err := os.Stat(target)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return false, nil
		}
		return false, err
	}
	return !info.IsDir(), nil
}

func (s *LocalStorage) resolveSafePath(key string) (string, error) {
	if strings.TrimSpace(key) == "" || strings.ContainsRune(key, '\x00') || strings.ContainsRune(key, '\\') {
		return "", ErrInvalidKey
	}
	if filepath.IsAbs(key) || strings.HasPrefix(key, "/") || strings.HasPrefix(key, "\\") {
		return "", ErrInvalidKey
	}
	cleaned := filepath.Clean(key)
	if cleaned == "." || cleaned == ".." || strings.HasPrefix(cleaned, ".."+string(filepath.Separator)) {
		return "", ErrInvalidKey
	}
	joined := filepath.Join(s.root, cleaned)
	if !isWithinRoot(s.root, joined) {
		return "", ErrInvalidKey
	}
	return joined, nil
}

func (s *LocalStorage) resolveExistingPath(key string) (string, error) {
	target, err := s.resolveSafePath(key)
	if err != nil {
		return "", err
	}
	resolved, err := filepath.EvalSymlinks(target)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return "", ErrNotFound
		}
		return "", err
	}
	if !isWithinRoot(s.root, resolved) {
		return "", ErrInvalidKey
	}
	return resolved, nil
}

func isWithinRoot(root, candidate string) bool {
	rel, err := filepath.Rel(root, candidate)
	if err != nil {
		return false
	}
	return rel != ".." && !strings.HasPrefix(rel, ".."+string(filepath.Separator))
}

// S3Storage reserves the future object-storage implementation for Phase 8 production.
type S3Storage struct{}

func (s *S3Storage) Put(context.Context, string, io.Reader, int64) error { return ErrNotImplemented }
func (s *S3Storage) Get(context.Context, string) (io.ReadCloser, error)  { return nil, ErrNotImplemented }
func (s *S3Storage) Delete(context.Context, string) error                { return ErrNotImplemented }
func (s *S3Storage) Exists(context.Context, string) (bool, error)        { return false, ErrNotImplemented }
