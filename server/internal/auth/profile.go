package auth

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/middleware"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type UserProfileDTO struct {
	Nickname      *string `json:"nickname"`
	BirthdayYear  *int    `json:"birthdayYear"`
	BirthdayMonth *int    `json:"birthdayMonth"`
	BirthdayDay   *int    `json:"birthdayDay"`
	ShareBirthday bool    `json:"shareBirthday"`
	Revision      int64   `json:"revision"`
	UpdatedAt     string  `json:"updatedAt"`
}

type PartnerProfileDTO struct {
	Nickname      *string `json:"nickname"`
	BirthdayYear  *int    `json:"birthdayYear"`
	BirthdayMonth *int    `json:"birthdayMonth"`
	BirthdayDay   *int    `json:"birthdayDay"`
	ShareBirthday bool    `json:"shareBirthday"`
}

type OptionalField[T any] struct {
	Set   bool
	Null  bool
	Value T
}

func (o *OptionalField[T]) UnmarshalJSON(data []byte) error {
	o.Set = true
	if string(data) == "null" {
		o.Null = true
		return nil
	}
	o.Null = false
	return json.Unmarshal(data, &o.Value)
}

type patchProfileRequest struct {
	Nickname         OptionalField[string] `json:"nickname"`
	BirthdayYear     OptionalField[int]    `json:"birthdayYear"`
	BirthdayMonth    OptionalField[int]    `json:"birthdayMonth"`
	BirthdayDay      OptionalField[int]    `json:"birthdayDay"`
	ShareBirthday    OptionalField[bool]   `json:"shareBirthday"`
	ExpectedRevision *int64                `json:"expectedRevision"`
}

type userProfileRow struct {
	ID              string    `gorm:"column:id"`
	Nickname        *string   `gorm:"column:nickname"`
	BirthdayYear    *int      `gorm:"column:birthday_year"`
	BirthdayMonth   *int      `gorm:"column:birthday_month"`
	BirthdayDay     *int      `gorm:"column:birthday_day"`
	ShareBirthday   bool      `gorm:"column:share_birthday"`
	ProfileRevision int64     `gorm:"column:profile_revision"`
	UpdatedAt       time.Time `gorm:"column:updated_at"`
}

func (userProfileRow) TableName() string { return "users" }

var ErrProfileRevisionConflict = errors.New("profile_revision_conflict")
var ErrInvalidBirthday = errors.New("invalid_birthday")

func ValidateBirthday(month, day int) bool {
	return ValidateBirthdayWithYear(nil, month, day)
}

func ValidateBirthdayWithYear(year *int, month, day int) bool {
	if month < 1 || month > 12 || day < 1 || day > 31 {
		return false
	}
	checkYear := 2024
	if year != nil {
		if *year < 1900 || *year > 2100 {
			return false
		}
		checkYear = *year
	}
	t := time.Date(checkYear, time.Month(month), day, 0, 0, 0, 0, time.UTC)
	return t.Year() == checkYear && int(t.Month()) == month && t.Day() == day
}

func SanitizeNickname(raw string) *string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil
	}
	switch trimmed {
	case "未有名姓", "未设置", "Anonymous", "Unknown", "null", "undefined":
		return nil
	}
	if utf8.RuneCountInString(trimmed) > 24 {
		runes := []rune(trimmed)
		trimmed = string(runes[:24])
	}
	return &trimmed
}

func (h *Handler) GetProfile(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	gs, ok := h.store.(*GormStore)
	if !ok {
		c.JSON(http.StatusOK, gin.H{
			"code": 0,
			"data": UserProfileDTO{
				UpdatedAt: h.now().UTC().Format(time.RFC3339),
			},
			"requestId": middleware.GetRequestID(c),
		})
		return
	}
	dto, err := gs.GetUserProfile(c.Request.Context(), userID)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{
			"code":      10500,
			"message":   "profile_load_failed",
			"requestId": middleware.GetRequestID(c),
		})
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"code":      0,
		"data":      dto,
		"requestId": middleware.GetRequestID(c),
	})
}

func (h *Handler) PatchProfile(c *gin.Context) {
	var req patchProfileRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"code":      10400,
			"message":   "invalid_request",
			"requestId": middleware.GetRequestID(c),
		})
		return
	}
	userID := middleware.GetAuthUserID(c)
	gs, ok := h.store.(*GormStore)
	if !ok {
		c.JSON(http.StatusOK, gin.H{
			"code": 0,
			"data": UserProfileDTO{
				UpdatedAt: h.now().UTC().Format(time.RFC3339),
			},
			"requestId": middleware.GetRequestID(c),
		})
		return
	}
	dto, err := gs.UpdateUserProfile(c.Request.Context(), userID, req, h.now().UTC())
	if err != nil {
		switch {
		case errors.Is(err, ErrInvalidBirthday):
			c.JSON(http.StatusBadRequest, gin.H{
				"code":      10400,
				"message":   "invalid_birthday",
				"requestId": middleware.GetRequestID(c),
			})
		case errors.Is(err, ErrProfileRevisionConflict):
			c.JSON(http.StatusConflict, gin.H{
				"code":      10409,
				"message":   "profile_revision_conflict",
				"requestId": middleware.GetRequestID(c),
			})
		default:
			c.JSON(http.StatusInternalServerError, gin.H{
				"code":      10500,
				"message":   "profile_update_failed",
				"requestId": middleware.GetRequestID(c),
			})
		}
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"code":      0,
		"data":      dto,
		"requestId": middleware.GetRequestID(c),
	})
}

func (s *GormStore) GetUserProfile(ctx context.Context, userID string) (UserProfileDTO, error) {
	var row userProfileRow
	if err := s.db.WithContext(ctx).Where("id = ?", userID).First(&row).Error; err != nil {
		return UserProfileDTO{}, err
	}
	return UserProfileDTO{
		Nickname:      row.Nickname,
		BirthdayYear:  row.BirthdayYear,
		BirthdayMonth: row.BirthdayMonth,
		BirthdayDay:   row.BirthdayDay,
		ShareBirthday: row.ShareBirthday && row.BirthdayMonth != nil && row.BirthdayDay != nil,
		Revision:      row.ProfileRevision,
		UpdatedAt:     row.UpdatedAt.UTC().Format(time.RFC3339),
	}, nil
}

func (s *GormStore) UpdateUserProfile(
	ctx context.Context,
	userID string,
	req patchProfileRequest,
	now time.Time,
) (UserProfileDTO, error) {
	var out UserProfileDTO
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var row userProfileRow
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ?", userID).
			First(&row).Error; err != nil {
			return err
		}
		if req.ExpectedRevision != nil && row.ProfileRevision != *req.ExpectedRevision {
			return ErrProfileRevisionConflict
		}

		if req.Nickname.Set {
			if req.Nickname.Null {
				row.Nickname = nil
			} else {
				row.Nickname = SanitizeNickname(req.Nickname.Value)
			}
		}

		if req.BirthdayYear.Set || req.BirthdayMonth.Set || req.BirthdayDay.Set {
			if (req.BirthdayMonth.Set && req.BirthdayMonth.Null) || (req.BirthdayDay.Set && req.BirthdayDay.Null) {
				if (req.BirthdayMonth.Set && !req.BirthdayMonth.Null) || (req.BirthdayDay.Set && !req.BirthdayDay.Null) {
					return ErrInvalidBirthday
				}
				row.BirthdayYear = nil
				row.BirthdayMonth = nil
				row.BirthdayDay = nil
				row.ShareBirthday = false
			} else if req.BirthdayMonth.Set && req.BirthdayDay.Set {
				var nextYear *int
				if req.BirthdayYear.Set && !req.BirthdayYear.Null {
					y := req.BirthdayYear.Value
					nextYear = &y
				}
				if !ValidateBirthdayWithYear(nextYear, req.BirthdayMonth.Value, req.BirthdayDay.Value) {
					return ErrInvalidBirthday
				}
				m := req.BirthdayMonth.Value
				d := req.BirthdayDay.Value
				row.BirthdayYear = nextYear
				row.BirthdayMonth = &m
				row.BirthdayDay = &d
			} else {
				return ErrInvalidBirthday
			}
		}

		if req.ShareBirthday.Set {
			if req.ShareBirthday.Null || row.BirthdayMonth == nil || row.BirthdayDay == nil {
				row.ShareBirthday = false
			} else {
				row.ShareBirthday = req.ShareBirthday.Value
			}
		}

		if row.BirthdayMonth == nil || row.BirthdayDay == nil {
			row.ShareBirthday = false
		}

		row.ProfileRevision++
		row.UpdatedAt = now

		if err := tx.Model(&userProfileRow{}).
			Where("id = ?", userID).
			Updates(map[string]any{
				"nickname":         row.Nickname,
				"birthday_year":    row.BirthdayYear,
				"birthday_month":   row.BirthdayMonth,
				"birthday_day":     row.BirthdayDay,
				"share_birthday":   row.ShareBirthday,
				"profile_revision": row.ProfileRevision,
				"updated_at":       row.UpdatedAt,
			}).Error; err != nil {
			return err
		}

		out = UserProfileDTO{
			Nickname:      row.Nickname,
			BirthdayYear:  row.BirthdayYear,
			BirthdayMonth: row.BirthdayMonth,
			BirthdayDay:   row.BirthdayDay,
			ShareBirthday: row.ShareBirthday,
			Revision:      row.ProfileRevision,
			UpdatedAt:     row.UpdatedAt.UTC().Format(time.RFC3339),
		}
		return nil
	})
	return out, err
}
