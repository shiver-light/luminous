package storage

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"path"
	"sort"
	"strconv"
	"strings"
	"time"
)

type S3Config struct {
	Endpoint        string
	Region          string
	Bucket          string
	AccessKeyID     string
	SecretAccessKey string
	UsePathStyle    bool
	MaxFileSizeBytes int64
	HTTPClient      *http.Client
	Now             func() time.Time
}

// S3Storage implements Storage and PresignStorage against any S3-compatible object store
// (AWS S3, Cloudflare R2, MinIO) using AWS Signature Version 4.
type S3Storage struct {
	endpoint        *url.URL
	region          string
	bucket          string
	accessKeyID     string
	secretAccessKey string
	usePathStyle    bool
	maxSizeBytes    int64
	client          *http.Client
	now             func() time.Time
}

func NewS3Storage(cfg S3Config) (*S3Storage, error) {
	ep := strings.TrimSpace(cfg.Endpoint)
	if ep == "" {
		return nil, errors.New("s3 endpoint must not be empty")
	}
	parsed, err := url.Parse(ep)
	if err != nil || parsed.Scheme == "" || parsed.Host == "" {
		return nil, fmt.Errorf("invalid s3 endpoint: %q", ep)
	}
	bucket := strings.TrimSpace(cfg.Bucket)
	if bucket == "" {
		return nil, errors.New("s3 bucket must not be empty")
	}
	if strings.TrimSpace(cfg.AccessKeyID) == "" || strings.TrimSpace(cfg.SecretAccessKey) == "" {
		return nil, errors.New("s3 accessKeyID and secretAccessKey must not be empty")
	}
	region := strings.TrimSpace(cfg.Region)
	if region == "" {
		region = "us-east-1"
	}
	maxSize := cfg.MaxFileSizeBytes
	if maxSize <= 0 {
		maxSize = 25 << 20
	}
	client := cfg.HTTPClient
	if client == nil {
		client = &http.Client{Timeout: 30 * time.Second}
	}
	nowFn := cfg.Now
	if nowFn == nil {
		nowFn = time.Now
	}
	return &S3Storage{
		endpoint:        parsed,
		region:          region,
		bucket:          bucket,
		accessKeyID:     cfg.AccessKeyID,
		secretAccessKey: cfg.SecretAccessKey,
		usePathStyle:    cfg.UsePathStyle,
		maxSizeBytes:    maxSize,
		client:          client,
		now:             nowFn,
	}, nil
}

func (s *S3Storage) Put(ctx context.Context, key string, reader io.Reader, size int64) error {
	cleanKey, err := sanitizeObjectKey(key)
	if err != nil {
		return err
	}
	if size > s.maxSizeBytes {
		return ErrFileTooLarge
	}
	data, err := io.ReadAll(io.LimitReader(reader, s.maxSizeBytes+1))
	if err != nil {
		return err
	}
	if int64(len(data)) > s.maxSizeBytes {
		return ErrFileTooLarge
	}

	payloadHash := sha256Hex(data)
	req, err := s.newSignedRequest(ctx, http.MethodPut, cleanKey, bytes.NewReader(data), int64(len(data)), payloadHash)
	if err != nil {
		return err
	}
	resp, err := s.client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		body, _ := io.ReadAll(io.LimitReader(resp.Body, 1024))
		return fmt.Errorf("s3 put failed (%d): %s", resp.StatusCode, strings.TrimSpace(string(body)))
	}
	return nil
}

func (s *S3Storage) Get(ctx context.Context, key string) (io.ReadCloser, error) {
	cleanKey, err := sanitizeObjectKey(key)
	if err != nil {
		return nil, err
	}
	req, err := s.newSignedRequest(ctx, http.MethodGet, cleanKey, nil, 0, sha256Hex(nil))
	if err != nil {
		return nil, err
	}
	resp, err := s.client.Do(req)
	if err != nil {
		return nil, err
	}
	if resp.StatusCode == http.StatusNotFound {
		_ = resp.Body.Close()
		return nil, ErrNotFound
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		body, _ := io.ReadAll(io.LimitReader(resp.Body, 1024))
		_ = resp.Body.Close()
		return nil, fmt.Errorf("s3 get failed (%d): %s", resp.StatusCode, strings.TrimSpace(string(body)))
	}
	return resp.Body, nil
}

func (s *S3Storage) Delete(ctx context.Context, key string) error {
	cleanKey, err := sanitizeObjectKey(key)
	if err != nil {
		return err
	}
	req, err := s.newSignedRequest(ctx, http.MethodDelete, cleanKey, nil, 0, sha256Hex(nil))
	if err != nil {
		return err
	}
	resp, err := s.client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode == http.StatusNotFound {
		return nil
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		body, _ := io.ReadAll(io.LimitReader(resp.Body, 1024))
		return fmt.Errorf("s3 delete failed (%d): %s", resp.StatusCode, strings.TrimSpace(string(body)))
	}
	return nil
}

func (s *S3Storage) Exists(ctx context.Context, key string) (bool, error) {
	cleanKey, err := sanitizeObjectKey(key)
	if err != nil {
		return false, err
	}
	req, err := s.newSignedRequest(ctx, http.MethodHead, cleanKey, nil, 0, sha256Hex(nil))
	if err != nil {
		return false, err
	}
	resp, err := s.client.Do(req)
	if err != nil {
		return false, err
	}
	defer resp.Body.Close()
	if resp.StatusCode == http.StatusNotFound {
		return false, nil
	}
	if resp.StatusCode >= 200 && resp.StatusCode < 300 {
		return true, nil
	}
	return false, fmt.Errorf("s3 head failed (%d)", resp.StatusCode)
}

func (s *S3Storage) PresignGetURL(ctx context.Context, key string, ttlSeconds int64) (string, error) {
	return s.presignURL(ctx, http.MethodGet, key, ttlSeconds)
}

func (s *S3Storage) PresignPutURL(ctx context.Context, key string, ttlSeconds int64) (string, error) {
	return s.presignURL(ctx, http.MethodPut, key, ttlSeconds)
}

func (s *S3Storage) presignURL(ctx context.Context, method, key string, ttlSeconds int64) (string, error) {
	if err := ctx.Err(); err != nil {
		return "", err
	}
	cleanKey, err := sanitizeObjectKey(key)
	if err != nil {
		return "", err
	}
	if ttlSeconds <= 0 {
		ttlSeconds = 300
	}
	target := s.objectURL(cleanKey)
	now := s.now().UTC()
	amzDate := now.Format("20060102T150405Z")
	dateStamp := now.Format("20060102")
	scope := fmt.Sprintf("%s/%s/s3/aws4_request", dateStamp, s.region)

	q := target.Query()
	q.Set("X-Amz-Algorithm", "AWS4-HMAC-SHA256")
	q.Set("X-Amz-Credential", s.accessKeyID+"/"+scope)
	q.Set("X-Amz-Date", amzDate)
	q.Set("X-Amz-Expires", strconv.FormatInt(ttlSeconds, 10))
	q.Set("X-Amz-SignedHeaders", "host")
	canonicalQuery := encodeCanonicalQuery(q)

	canonicalHeaders := "host:" + target.Host + "\n"
	canonicalRequest := strings.Join([]string{
		method,
		canonicalURI(target.EscapedPath()),
		canonicalQuery,
		canonicalHeaders,
		"host",
		"UNSIGNED-PAYLOAD",
	}, "\n")

	stringToSign := strings.Join([]string{
		"AWS4-HMAC-SHA256",
		amzDate,
		scope,
		sha256Hex([]byte(canonicalRequest)),
	}, "\n")

	sig := hex.EncodeToString(hmacSHA256(signingKey(s.secretAccessKey, dateStamp, s.region, "s3"), stringToSign))
	target.RawQuery = canonicalQuery + "&X-Amz-Signature=" + sig
	return target.String(), nil
}

func (s *S3Storage) objectURL(cleanKey string) *url.URL {
	u := *s.endpoint
	basePath := strings.TrimSuffix(u.Path, "/")
	if s.usePathStyle {
		u.Path = basePath + "/" + s.bucket + "/" + cleanKey
	} else {
		u.Host = s.bucket + "." + u.Host
		u.Path = basePath + "/" + cleanKey
	}
	return &u
}

func (s *S3Storage) newSignedRequest(ctx context.Context, method, cleanKey string, body io.Reader, contentLength int64, payloadHash string) (*http.Request, error) {
	target := s.objectURL(cleanKey)
	req, err := http.NewRequestWithContext(ctx, method, target.String(), body)
	if err != nil {
		return nil, err
	}
	if contentLength > 0 {
		req.ContentLength = contentLength
	}
	now := s.now().UTC()
	amzDate := now.Format("20060102T150405Z")
	dateStamp := now.Format("20060102")
	scope := fmt.Sprintf("%s/%s/s3/aws4_request", dateStamp, s.region)

	req.Header.Set("Host", target.Host)
	req.Header.Set("X-Amz-Date", amzDate)
	req.Header.Set("X-Amz-Content-Sha256", payloadHash)

	canonicalHeaders := fmt.Sprintf("host:%s\nx-amz-content-sha256:%s\nx-amz-date:%s\n", target.Host, payloadHash, amzDate)
	signedHeaders := "host;x-amz-content-sha256;x-amz-date"

	canonicalRequest := strings.Join([]string{
		method,
		canonicalURI(target.EscapedPath()),
		encodeCanonicalQuery(target.Query()),
		canonicalHeaders,
		signedHeaders,
		payloadHash,
	}, "\n")

	stringToSign := strings.Join([]string{
		"AWS4-HMAC-SHA256",
		amzDate,
		scope,
		sha256Hex([]byte(canonicalRequest)),
	}, "\n")

	sig := hex.EncodeToString(hmacSHA256(signingKey(s.secretAccessKey, dateStamp, s.region, "s3"), stringToSign))
	req.Header.Set("Authorization", fmt.Sprintf(
		"AWS4-HMAC-SHA256 Credential=%s/%s, SignedHeaders=%s, Signature=%s",
		s.accessKeyID, scope, signedHeaders, sig,
	))
	return req, nil
}

func sanitizeObjectKey(key string) (string, error) {
	if strings.TrimSpace(key) == "" || strings.ContainsRune(key, '\x00') || strings.ContainsRune(key, '\\') {
		return "", ErrInvalidKey
	}
	if strings.HasPrefix(key, "/") {
		return "", ErrInvalidKey
	}
	cleaned := path.Clean(key)
	if cleaned == "." || cleaned == ".." || strings.HasPrefix(cleaned, "../") {
		return "", ErrInvalidKey
	}
	return cleaned, nil
}

func canonicalURI(escapedPath string) string {
	if escapedPath == "" {
		return "/"
	}
	return escapedPath
}

func encodeCanonicalQuery(values url.Values) string {
	if len(values) == 0 {
		return ""
	}
	keys := make([]string, 0, len(values))
	for k := range values {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	parts := make([]string, 0, len(keys))
	for _, k := range keys {
		vals := append([]string(nil), values[k]...)
		sort.Strings(vals)
		ek := awsPercentEncode(k)
		for _, v := range vals {
			parts = append(parts, ek+"="+awsPercentEncode(v))
		}
	}
	return strings.Join(parts, "&")
}

func awsPercentEncode(s string) string {
	escaped := url.QueryEscape(s)
	escaped = strings.ReplaceAll(escaped, "+", "%20")
	escaped = strings.ReplaceAll(escaped, "*", "%2A")
	return strings.ReplaceAll(escaped, "%7E", "~")
}

func sha256Hex(data []byte) string {
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])
}

func hmacSHA256(key []byte, data string) []byte {
	mac := hmac.New(sha256.New, key)
	_, _ = mac.Write([]byte(data))
	return mac.Sum(nil)
}

func signingKey(secret, dateStamp, region, service string) []byte {
	kDate := hmacSHA256([]byte("AWS4"+secret), dateStamp)
	kRegion := hmacSHA256(kDate, region)
	kService := hmacSHA256(kRegion, service)
	return hmacSHA256(kService, "aws4_request")
}
