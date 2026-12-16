package middleware

import (
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
)

const (
	AuthUserIDKey    = "authUserId"
	AuthDeviceIDKey  = "authDeviceId"
	AuthSessionIDKey = "authSessionId"
)

type TokenVerifier interface {
	VerifyBearerToken(token string) (userID, deviceID, sessionID string, err error)
}

func RequireAuth(verifier TokenVerifier) gin.HandlerFunc {
	return func(c *gin.Context) {
		authHeader := strings.TrimSpace(c.GetHeader("Authorization"))
		if !strings.HasPrefix(authHeader, "Bearer ") {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{
				"code":      10401,
				"message":   "missing_bearer_token",
				"requestId": GetRequestID(c),
			})
			return
		}
		token := strings.TrimSpace(strings.TrimPrefix(authHeader, "Bearer "))
		userID, deviceID, sessionID, err := verifier.VerifyBearerToken(token)
		if err != nil {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{
				"code":      10401,
				"message":   "invalid_or_expired_token",
				"requestId": GetRequestID(c),
			})
			return
		}
		c.Set(AuthUserIDKey, userID)
		c.Set(AuthDeviceIDKey, deviceID)
		c.Set(AuthSessionIDKey, sessionID)
		c.Next()
	}
}

func GetAuthUserID(c *gin.Context) string {
	return c.GetString(AuthUserIDKey)
}

func GetAuthDeviceID(c *gin.Context) string {
	return c.GetString(AuthDeviceIDKey)
}

func GetAuthSessionID(c *gin.Context) string {
	return c.GetString(AuthSessionIDKey)
}
