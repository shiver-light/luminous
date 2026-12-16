package session

import (
	"crypto/sha256"
	"encoding/binary"
	"errors"
	"fmt"
	"math/rand"
	"time"
)

const (
	SelectionRandom         = "random"
	SelectionFree           = "free"
	SelectionThreeChoice    = "threeChoice"
	SelectionPickForPartner = "pickForPartner"

	CadenceOccasional = "occasional"
	CadenceDaily      = "daily"
	CadenceWeekly     = "weekly"
	CadenceWeekend    = "weekend"

	ScheduleToday     = "today"
	ScheduleNextDay   = "next_day"
	ScheduleScheduled = "scheduled"

	StatusCancelled = "cancelled"
)

var (
	ErrPickForPartnerRequiresHalfFrame = errors.New("pick_for_partner_requires_half_frame")
	ErrRevisionConflict                = errors.New("revision_conflict")
	ErrSelectionAlreadySubmitted       = errors.New("selection_already_submitted")
	ErrInvalidCandidateChoice          = errors.New("invalid_candidate_choice")
	ErrSelectionAlreadyLocked          = errors.New("selection_already_locked")
	ErrCannotCancelAfterShot           = errors.New("cannot_cancel_after_shot")
	ErrCannotWithdraw                  = errors.New("cannot_withdraw_in_current_state")
)

type PromptCandidate struct {
	PromptID       string `json:"promptId"`
	PromptTitle    string `json:"promptTitle"`
	PromptType     string `json:"promptType"`
	VisualSeed     int64  `json:"visualSeed"`
	CatalogVersion string `json:"catalogVersion"`
	FromLabel      string `json:"fromLabel,omitempty"`
}

type CadenceState struct {
	CadenceMode           string  `json:"cadenceMode"`
	CadenceWeekday        *int    `json:"cadenceWeekday,omitempty"`
	PendingCadenceMode    *string `json:"pendingCadenceMode,omitempty"`
	PendingCadenceWeekday *int    `json:"pendingCadenceWeekday,omitempty"`
	PendingByUserID       *string `json:"pendingByUserId,omitempty"`
	DeciderTurn           string  `json:"deciderTurn"`
}

// ComputeSessionWindow computes the left-closed, right-open [startsAt, expiresAt) UTC window
// for sessionDate in the given IANA timezone, advancing to the next local midnight (never fixed +24h).
func ComputeSessionWindow(sessionDate, tzName string) (time.Time, time.Time, error) {
	loc, err := time.LoadLocation(tzName)
	if err != nil {
		return time.Time{}, time.Time{}, err
	}
	parsed, err := time.ParseInLocation("2006-01-02", sessionDate, loc)
	if err != nil {
		return time.Time{}, time.Time{}, err
	}
	startsAt := time.Date(parsed.Year(), parsed.Month(), parsed.Day(), 0, 0, 0, 0, loc)
	nextDay := parsed.AddDate(0, 0, 1)
	expiresAt := time.Date(nextDay.Year(), nextDay.Month(), nextDay.Day(), 0, 0, 0, 0, loc)
	return startsAt.UTC(), expiresAt.UTC(), nil
}

// IsInSessionWindow checks left-closed right-open [startsAt, expiresAt).
func IsInSessionWindow(now, startsAt, expiresAt time.Time) bool {
	return !now.Before(startsAt) && now.Before(expiresAt)
}

var defaultSharedCatalog = []PromptCandidate{
	{PromptID: "sh_light_01", PromptTitle: "窗边的斜光", PromptType: "light", CatalogVersion: "1.0"},
	{PromptID: "sh_poetry_02", PromptTitle: "静止的微风", PromptType: "poetry", CatalogVersion: "1.0"},
	{PromptID: "sh_color_03", PromptTitle: "灰绿与旧墙", PromptType: "color", CatalogVersion: "1.0"},
	{PromptID: "sh_geom_04", PromptTitle: "两个重叠的影", PromptType: "geometry", CatalogVersion: "1.0"},
	{PromptID: "sh_walk_05", PromptTitle: "走到第三个路口", PromptType: "walk", CatalogVersion: "1.0"},
	{PromptID: "sh_obj_06", PromptTitle: "桌角的茶杯", PromptType: "object", CatalogVersion: "1.0"},
	{PromptID: "sh_emo_07", PromptTitle: "安静的下午", PromptType: "emotion", CatalogVersion: "1.0"},
	{PromptID: "sh_tex_08", PromptTitle: "潮湿的石阶", PromptType: "texture", CatalogVersion: "1.0"},
}

func DrawCandidates(seed int64, salt string, count int) []PromptCandidate {
	sum := sha256.Sum256([]byte(fmt.Sprintf("%d:%s", seed, salt)))
	rng := rand.New(rand.NewSource(int64(binary.BigEndian.Uint64(sum[:8]))))
	pool := make([]PromptCandidate, len(defaultSharedCatalog))
	copy(pool, defaultSharedCatalog)
	rng.Shuffle(len(pool), func(i, j int) { pool[i], pool[j] = pool[j], pool[i] })
	if count > len(pool) {
		count = len(pool)
	}
	out := make([]PromptCandidate, 0, count)
	for i := 0; i < count; i++ {
		c := pool[i]
		c.VisualSeed = int64(rng.Int63())
		out = append(out, c)
	}
	return out
}
