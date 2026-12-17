package session

import (
	"crypto/sha256"
	"encoding/binary"
	"errors"
	"fmt"
	"time"
)

const (
	SelectionRandom         = "random"
	SelectionFree           = "free"
	SelectionThreeChoice    = "threeChoice"
	SelectionChooseOneOf3   = "chooseOneOfThree"
	SelectionPickForPartner = "pickForPartner"

	ScheduleSameDay    = "sameDay"
	ScheduleAcrossDays = "acrossDays"

	LifecycleAvailable  = "available"
	LifecycleConfigured = "configured"
	LifecyclePartial    = "partial"
	LifecycleDeveloping = "developing"
	LifecycleCompleted  = "completed"
	LifecycleExpired    = "expired"
	LifecycleCancelled  = "cancelled"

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
	EnglishTitle   string `json:"englishTitle,omitempty"`
	PromptType     string `json:"promptType"`
	Hint           string `json:"hint,omitempty"`
	VisualSeed     int64  `json:"visualSeed"`
	CatalogVersion string `json:"catalogVersion"`
	FromLabel      string `json:"fromLabel,omitempty"`
	ColorHexA      string `json:"colorHexA,omitempty"`
	ColorHexB      string `json:"colorHexB,omitempty"`
	ColorNameA     string `json:"colorNameA,omitempty"`
	ColorNameB     string `json:"colorNameB,omitempty"`
	FirstPrompt    string `json:"firstPrompt,omitempty"`
	SecondPrompt   string `json:"secondPrompt,omitempty"`
	IsSpecial      bool   `json:"isSpecial,omitempty"`
}

type ParticipantAssignment struct {
	UserID           string `json:"userId"`
	AssignmentIndex  int    `json:"assignmentIndex"`
	FrameIndex       int    `json:"frameIndex"`
	ExposureIndex    int    `json:"exposureIndex"`
	AssignedPrompt   string `json:"assignedPrompt,omitempty"`
	AssignedColorHex string `json:"assignedColorHex,omitempty"`
	ScheduledDay     string `json:"scheduledDay,omitempty"`
}

type TogetherPreferences struct {
	InspirationMode        string  `json:"inspirationMode"`
	CaptureFormat          string  `json:"captureFormat"`
	PendingInspirationMode *string `json:"pendingInspirationMode,omitempty"`
	PendingCaptureFormat   *string `json:"pendingCaptureFormat,omitempty"`
	PendingEffectiveDate   *string `json:"pendingEffectiveDate,omitempty"`
	RoleTurn               string  `json:"roleTurn"`
	NextRoleTurn           string  `json:"nextRoleTurn"`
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

func DrawCandidates(seed int64, salt string, count int) []PromptCandidate {
	return DrawCandidatesForFormat(seed, salt, "single", count)
}

func DrawCandidatesForFormat(seed int64, salt, format string, count int) []PromptCandidate {
	sum := sha256.Sum256([]byte(fmt.Sprintf("%d:%s:%s", seed, salt, format)))
	derivedSeed := int64(binary.BigEndian.Uint64(sum[:8]) & 0x7fffffffffffffff)
	if salt == "threeChoice" && count == 3 {
		return selectThreeChoiceCandidates(derivedSeed, count, format)
	}
	return selectWeightedCatalogCandidates(derivedSeed, count, format)
}
