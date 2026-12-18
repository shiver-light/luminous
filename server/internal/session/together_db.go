package session

import (
	"context"
	"encoding/json"
	"errors"
	"time"

	"github.com/luminous-photo/luminous/server/internal/auth"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

type togetherPreferencesDB struct {
	PairingID              string    `gorm:"column:pairing_id;type:uuid;primaryKey"`
	InspirationMode        string    `gorm:"column:inspiration_mode"`
	CaptureFormat          string    `gorm:"column:capture_format"`
	PendingInspirationMode *string   `gorm:"column:pending_inspiration_mode"`
	PendingCaptureFormat   *string   `gorm:"column:pending_capture_format"`
	PendingEffectiveDate   *string   `gorm:"column:pending_effective_date"`
	NextRoleTurn           string    `gorm:"column:next_role_turn"`
	UpdatedAt              time.Time `gorm:"column:updated_at"`
}

func (togetherPreferencesDB) TableName() string { return "together_preferences" }

type togetherDailyPromptLockDB struct {
	PairingID      string    `gorm:"column:pairing_id;type:uuid;primaryKey"`
	SessionDate    string    `gorm:"column:session_date;primaryKey"`
	SelectionMode  string    `gorm:"column:selection_mode"`
	SharedSeed     int64     `gorm:"column:shared_seed"`
	CandidatesJSON []byte    `gorm:"column:candidates_json;type:jsonb"`
	CreatedAt      time.Time `gorm:"column:created_at"`
}

func (togetherDailyPromptLockDB) TableName() string { return "together_daily_prompt_locks" }

type sharedSessionFullDB struct {
	ID                string     `gorm:"column:id;type:uuid;primaryKey"`
	PairingID         string     `gorm:"column:pairing_id;type:uuid"`
	SessionDate       string     `gorm:"column:session_date"`
	InitiatorUserID   string     `gorm:"column:initiator_user_id;type:uuid"`
	UserAID           string     `gorm:"column:user_a_id;type:uuid"`
	UserBID           string     `gorm:"column:user_b_id;type:uuid"`
	InitiatorTimezone string     `gorm:"column:initiator_timezone"`
	PartnerTimezone   *string    `gorm:"column:partner_timezone"`
	SharedSeed        int64      `gorm:"column:shared_seed"`
	PromptID          string     `gorm:"column:prompt_id"`
	PromptTitle       string     `gorm:"column:prompt_title"`
	PromptType             string     `gorm:"column:prompt_type"`
	CaptureFormat          string     `gorm:"column:capture_format"`
	ConfirmedCaptureFormat *string    `gorm:"column:confirmed_capture_format"`
	PromptLocked           bool       `gorm:"column:prompt_locked"`
	CaptureFormatLocked    bool       `gorm:"column:capture_format_locked"`
	CaptureSchedule        string     `gorm:"column:capture_schedule"`
	Status            string     `gorm:"column:status"`
	LifecycleState    string     `gorm:"column:lifecycle_state"`
	Revision          int64      `gorm:"column:revision"`
	StartsAt          *time.Time `gorm:"column:starts_at"`
	ExpiresAt         time.Time  `gorm:"column:expires_at"`
	SelectionMode     string     `gorm:"column:selection_mode"`
	ScheduleKind      string     `gorm:"column:schedule_kind"`
	CandidatesJSON    []byte     `gorm:"column:candidates_json;type:jsonb"`
	UserAChoiceID     *string    `gorm:"column:user_a_choice_id"`
	UserBChoiceID     *string    `gorm:"column:user_b_choice_id"`
	UserAPromptJSON   []byte     `gorm:"column:user_a_prompt_json;type:jsonb"`
	UserBPromptJSON   []byte     `gorm:"column:user_b_prompt_json;type:jsonb"`
	SelectionLockedAt *time.Time `gorm:"column:selection_locked_at"`
	SelectedByUserID  *string    `gorm:"column:selected_by_user_id;type:uuid"`
	AssignmentsJSON   []byte     `gorm:"column:assignments_json;type:jsonb"`
	RoleTurn          string     `gorm:"column:role_turn"`
	RoleRotated       bool       `gorm:"column:role_rotated"`
	UserAShotAt        *time.Time `gorm:"column:user_a_shot_at"`
	UserBShotAt        *time.Time `gorm:"column:user_b_shot_at"`
	UserAShootOpID     *string    `gorm:"column:user_a_shoot_op_id"`
	UserBShootOpID     *string    `gorm:"column:user_b_shoot_op_id"`
	UserACaptureFailed bool       `gorm:"column:user_a_capture_failed"`
	UserBCaptureFailed bool       `gorm:"column:user_b_capture_failed"`
	CancelledAt        *time.Time `gorm:"column:cancelled_at"`
	CompletedAt       *time.Time `gorm:"column:completed_at"`
	CreatedAt         time.Time  `gorm:"column:created_at"`
	UpdatedAt         time.Time  `gorm:"column:updated_at"`
}

func (sharedSessionFullDB) TableName() string { return "shared_sessions" }

func NewTogetherServiceWithDB(db *gorm.DB, now func() time.Time) *TogetherService {
	svc := NewTogetherService(now)
	svc.db = db
	return svc
}

func (r *sharedSessionFullDB) toRecord() *togetherSessionRecord {
	var bundle TogetherCandidateBundle
	if len(r.CandidatesJSON) > 0 {
		_ = json.Unmarshal(r.CandidatesJSON, &bundle)
	}
	var pA, pB *PromptCandidate
	if len(r.UserAPromptJSON) > 0 {
		var tmp PromptCandidate
		if json.Unmarshal(r.UserAPromptJSON, &tmp) == nil && tmp.PromptID != "" {
			pA = &tmp
		}
	}
	if len(r.UserBPromptJSON) > 0 {
		var tmp PromptCandidate
		if json.Unmarshal(r.UserBPromptJSON, &tmp) == nil && tmp.PromptID != "" {
			pB = &tmp
		}
	}
	var assignments []ParticipantAssignment
	if len(r.AssignmentsJSON) > 0 {
		_ = json.Unmarshal(r.AssignmentsJSON, &assignments)
	}
	startsAt := r.CreatedAt
	if r.StartsAt != nil {
		startsAt = *r.StartsAt
	}
	schedule := r.CaptureSchedule
	if schedule == "" {
		schedule = ScheduleSameDay
	}
	lifecycle := r.LifecycleState
	if lifecycle == "" {
		lifecycle = LifecycleAvailable
	}
	return &togetherSessionRecord{
		SessionID:         r.ID,
		PairingID:         r.PairingID,
		SessionDate:       r.SessionDate,
		InitiatorUserID:   r.InitiatorUserID,
		UserAID:           r.UserAID,
		UserBID:           r.UserBID,
		CaptureFormat:          r.CaptureFormat,
		ConfirmedCaptureFormat: r.ConfirmedCaptureFormat,
		PromptLocked:           r.PromptLocked || r.SelectionLockedAt != nil,
		CaptureFormatLocked:    r.CaptureFormatLocked,
		CaptureSchedule:        schedule,
		SelectionMode:     r.SelectionMode,
		ScheduleKind:      r.ScheduleKind,
		Status:            r.Status,
		LifecycleState:    lifecycle,
		Revision:          r.Revision,
		StartsAt:          startsAt,
		ExpiresAt:         r.ExpiresAt,
		SharedSeed:        r.SharedSeed,
		Bundle:            bundle,
		UserAChoiceID:     r.UserAChoiceID,
		UserBChoiceID:     r.UserBChoiceID,
		SelectedByUserID:  r.SelectedByUserID,
		Assignments:       assignments,
		RoleRotated:       r.RoleRotated,
		UserAPrompt:       pA,
		UserBPrompt:       pB,
		SelectionLockedAt: r.SelectionLockedAt,
		UserAShotAt:       r.UserAShotAt,
		UserBShotAt:       r.UserBShotAt,
		CancelledAt:       r.CancelledAt,
		CompletedAt:       r.CompletedAt,
	}
}

func (s *TogetherService) loadOrInitPreferencesDB(ctx context.Context, pairingID, dateKey string) (TogetherPreferences, error) {
	var row togetherPreferencesDB
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("pairing_id = ?", pairingID).
			First(&row).Error
		if errors.Is(err, gorm.ErrRecordNotFound) {
			row = togetherPreferencesDB{
				PairingID:       pairingID,
				InspirationMode: SelectionChooseOneOf3,
				CaptureFormat:   "single",
				NextRoleTurn:    "A",
				UpdatedAt:       s.now().UTC(),
			}
			if err := tx.Clauses(clause.OnConflict{DoNothing: true}).Create(&row).Error; err != nil {
				return err
			}
			return tx.Where("pairing_id = ?", pairingID).First(&row).Error
		}
		if err != nil {
			return err
		}
		if dateKey != "" && row.PendingEffectiveDate != nil && dateKey >= *row.PendingEffectiveDate {
			changed := false
			if row.PendingInspirationMode != nil && *row.PendingInspirationMode != "" {
				row.InspirationMode = *row.PendingInspirationMode
				row.PendingInspirationMode = nil
				changed = true
			}
			if row.PendingCaptureFormat != nil && *row.PendingCaptureFormat != "" {
				row.CaptureFormat = *row.PendingCaptureFormat
				row.PendingCaptureFormat = nil
				changed = true
			}
			row.PendingEffectiveDate = nil
			if changed {
				row.UpdatedAt = s.now().UTC()
				return tx.Save(&row).Error
			}
		}
		return nil
	})
	if err != nil {
		return TogetherPreferences{}, err
	}
	return TogetherPreferences{
		InspirationMode:        row.InspirationMode,
		CaptureFormat:          row.CaptureFormat,
		PendingInspirationMode: row.PendingInspirationMode,
		PendingCaptureFormat:   row.PendingCaptureFormat,
		PendingEffectiveDate:   row.PendingEffectiveDate,
		RoleTurn:               row.NextRoleTurn,
		NextRoleTurn:           row.NextRoleTurn,
	}, nil
}

func (s *TogetherService) updatePreferencesDB(ctx context.Context, pairingID, todayKey, tomorrowKey string, inspMode, capFormat *string) (TogetherPreferences, error) {
	var row togetherPreferencesDB
	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("pairing_id = ?", pairingID).
			First(&row).Error; errors.Is(err, gorm.ErrRecordNotFound) {
			row = togetherPreferencesDB{
				PairingID:       pairingID,
				InspirationMode: SelectionChooseOneOf3,
				CaptureFormat:   "single",
				NextRoleTurn:    "A",
				UpdatedAt:       s.now().UTC(),
			}
			if err := tx.Create(&row).Error; err != nil {
				return err
			}
		} else if err != nil {
			return err
		}

		// Check if today already has an active/locked session. If so, apply tomorrow.
		var count int64
		if err := tx.Model(&sharedSessionFullDB{}).
			Where("pairing_id = ? AND session_date = ? AND status <> ? AND status <> ?", pairingID, todayKey, StatusExpired, StatusCancelled).
			Count(&count).Error; err != nil {
			return err
		}
		if count > 0 {
			if inspMode != nil {
				row.PendingInspirationMode = inspMode
				row.PendingEffectiveDate = &tomorrowKey
			}
			if capFormat != nil {
				row.PendingCaptureFormat = capFormat
				row.PendingEffectiveDate = &tomorrowKey
			}
		} else {
			if inspMode != nil {
				row.InspirationMode = *inspMode
			}
			if capFormat != nil {
				row.CaptureFormat = *capFormat
			}
		}
		row.UpdatedAt = s.now().UTC()
		return tx.Save(&row).Error
	})
	if err != nil {
		return TogetherPreferences{}, err
	}
	return TogetherPreferences{
		InspirationMode:        row.InspirationMode,
		CaptureFormat:          row.CaptureFormat,
		PendingInspirationMode: row.PendingInspirationMode,
		PendingCaptureFormat:   row.PendingCaptureFormat,
		PendingEffectiveDate:   row.PendingEffectiveDate,
		RoleTurn:               row.NextRoleTurn,
		NextRoleTurn:           row.NextRoleTurn,
	}, nil
}

func (s *TogetherService) getOrCreateDayContextDB(
	ctx context.Context,
	pairingID, userA, userB, userID, dateKey, tz string,
	startsAt, expiresAt time.Time,
) (*togetherSessionRecord, TogetherPreferences, error) {
	pref, err := s.loadOrInitPreferencesDB(ctx, pairingID, dateKey)
	if err != nil {
		return nil, TogetherPreferences{}, err
	}
	var out *togetherSessionRecord
	err = s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var existing sharedSessionFullDB
		err := tx.Where("pairing_id = ? AND session_date = ? AND status <> ? AND status <> ?",
			pairingID, dateKey, StatusExpired, StatusCancelled).
			First(&existing).Error
		if err == nil {
			out = existing.toRecord()
			pref.RoleTurn = existing.RoleTurn
			return nil
		}
		if !errors.Is(err, gorm.ErrRecordNotFound) {
			return err
		}

		// Ensure daily prompt lock exists so retries never re-draw candidates.
		var lockRow togetherDailyPromptLockDB
		err = tx.Where("pairing_id = ? AND session_date = ?", pairingID, dateKey).First(&lockRow).Error
		var bundle TogetherCandidateBundle
		var seed int64
		if errors.Is(err, gorm.ErrRecordNotFound) {
			seed, _ = resolveSeed(nil)
			bundle.Shared = DrawCandidatesForFormat(seed, "threeChoice", pref.CaptureFormat, 3)
			cBytes, _ := json.Marshal(bundle)
			lockRow = togetherDailyPromptLockDB{
				PairingID:      pairingID,
				SessionDate:    dateKey,
				SelectionMode:  SelectionChooseOneOf3,
				SharedSeed:     seed,
				CandidatesJSON: cBytes,
				CreatedAt:      s.now().UTC(),
			}
			if err := tx.Clauses(clause.OnConflict{DoNothing: true}).Create(&lockRow).Error; err != nil {
				return err
			}
			if err := tx.Where("pairing_id = ? AND session_date = ?", pairingID, dateKey).First(&lockRow).Error; err != nil {
				return err
			}
			_ = json.Unmarshal(lockRow.CandidatesJSON, &bundle)
			seed = lockRow.SharedSeed
		} else if err != nil {
			return err
		} else {
			_ = json.Unmarshal(lockRow.CandidatesJSON, &bundle)
			seed = lockRow.SharedSeed
		}

		now := s.now().UTC()
		id, err := auth.NewUUIDv4()
		if err != nil {
			return err
		}
		format := pref.CaptureFormat
		if format == "" {
			format = "single"
		}
		roleTurn := pref.NextRoleTurn
		if roleTurn != "B" {
			roleTurn = "A"
		}
		cBytes, _ := json.Marshal(bundle)
		row := sharedSessionFullDB{
			ID:                id,
			PairingID:         pairingID,
			SessionDate:       dateKey,
			InitiatorUserID:   userID,
			UserAID:           userA,
			UserBID:           userB,
			InitiatorTimezone: tz,
			SharedSeed:        seed,
			PromptID:          "",
			PromptTitle:       "",
			PromptType:        lockRow.SelectionMode,
			CaptureFormat:     format,
			CaptureSchedule:   ScheduleSameDay,
			Status:            StatusWaitingPartner,
			LifecycleState:    LifecycleAvailable,
			Revision:          1,
			StartsAt:          &startsAt,
			ExpiresAt:         expiresAt,
			SelectionMode:     lockRow.SelectionMode,
			ScheduleKind:      "today",
			CandidatesJSON:    cBytes,
			RoleTurn:          roleTurn,
			CreatedAt:         now,
			UpdatedAt:         now,
		}

		if (lockRow.SelectionMode == SelectionRandom || lockRow.SelectionMode == SelectionFree) && len(bundle.Shared) > 0 {
			chosen := bundle.Shared[0]
			pBytes, _ := json.Marshal(chosen)
			assignments := buildParticipantAssignments(userA, userB, roleTurn, ScheduleSameDay, chosen)
			aBytes, _ := json.Marshal(assignments)
			row.PromptID = chosen.PromptID
			row.PromptTitle = chosen.PromptTitle
			row.PromptType = chosen.PromptType
			row.UserAChoiceID = &chosen.PromptID
			row.UserBChoiceID = &chosen.PromptID
			row.UserAPromptJSON = pBytes
			row.UserBPromptJSON = pBytes
			row.AssignmentsJSON = aBytes
			row.SelectionLockedAt = &now
			row.PromptLocked = true
			row.CaptureFormatLocked = false
			row.ConfirmedCaptureFormat = nil
			row.Status = StatusReady
			row.LifecycleState = LifecycleConfigured
		}

		if err := tx.Clauses(clause.OnConflict{DoNothing: true}).Create(&row).Error; err != nil {
			return err
		}
		var saved sharedSessionFullDB
		if err := tx.Where("pairing_id = ? AND session_date = ? AND status <> ? AND status <> ?",
			pairingID, dateKey, StatusExpired, StatusCancelled).
			First(&saved).Error; err != nil {
			return err
		}
		out = saved.toRecord()
		pref.RoleTurn = saved.RoleTurn
		return nil
	})
	return out, pref, err
}

func (s *TogetherService) getCurrentTogetherDB(
	ctx context.Context,
	pairingID, date string,
	now time.Time,
) (*togetherSessionRecord, TogetherPreferences, error) {
	if s.db == nil {
		return nil, TogetherPreferences{}, nil
	}
	var row sharedSessionFullDB
	q := s.db.WithContext(ctx).
		Where("pairing_id = ? AND status <> ? AND status <> ?", pairingID, StatusCancelled, StatusExpired).
		Where("(expires_at > ? OR (capture_schedule = ? AND (user_a_shot_at IS NOT NULL OR user_b_shot_at IS NOT NULL)))", now, ScheduleAcrossDays)
	if date != "" {
		q = q.Where("session_date = ?", date)
	}
	err := q.Order("session_date DESC, updated_at DESC").First(&row).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, TogetherPreferences{}, nil
	}
	if err != nil {
		return nil, TogetherPreferences{}, err
	}
	var pRow togetherPreferencesDB
	pref := TogetherPreferences{
		InspirationMode: row.SelectionMode,
		CaptureFormat:   row.CaptureFormat,
		RoleTurn:        row.RoleTurn,
		NextRoleTurn:    row.RoleTurn,
	}
	if pErr := s.db.WithContext(ctx).Where("pairing_id = ?", pairingID).First(&pRow).Error; pErr == nil {
		pref.InspirationMode = pRow.InspirationMode
		pref.CaptureFormat = pRow.CaptureFormat
		pref.PendingInspirationMode = pRow.PendingInspirationMode
		pref.PendingCaptureFormat = pRow.PendingCaptureFormat
		pref.PendingEffectiveDate = pRow.PendingEffectiveDate
		pref.NextRoleTurn = pRow.NextRoleTurn
	}
	return row.toRecord(), pref, nil
}

func (s *TogetherService) resolveSessionAccessDB(ctx context.Context, sessionID, userID string) (string, bool, bool) {
	if s.db == nil {
		return "", false, false
	}
	var row sharedSessionFullDB
	err := s.db.WithContext(ctx).
		Where("id = ? AND (user_a_id = ? OR user_b_id = ?)", sessionID, userID, userID).
		First(&row).Error
	if err != nil {
		return "", false, false
	}
	expired := row.Status == StatusExpired || row.Status == StatusCancelled
	return row.PairingID, expired, true
}

func (s *TogetherService) confirmFirstWinsDB(
	ctx context.Context,
	sessionID, userID, choiceID, format string,
	now time.Time,
) (*togetherSessionRecord, TogetherPreferences, bool, int, string, error) {
	var out *togetherSessionRecord
	var pref TogetherPreferences
	var alreadyConfirmed bool
	var errStatus int
	var errMsg string

	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var row sharedSessionFullDB
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ?", sessionID).
			First(&row).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				errStatus = 404
				errMsg = "session_not_found"
				return nil
			}
			return err
		}
		if row.UserAID != userID && row.UserBID != userID {
			errStatus = 404
			errMsg = "session_not_found"
			return nil
		}
		rec := row.toRecord()
		var pRow togetherPreferencesDB
		if err := tx.Where("pairing_id = ?", row.PairingID).First(&pRow).Error; err == nil {
			pref = TogetherPreferences{
				InspirationMode:        pRow.InspirationMode,
				CaptureFormat:          pRow.CaptureFormat,
				PendingInspirationMode: pRow.PendingInspirationMode,
				PendingCaptureFormat:   pRow.PendingCaptureFormat,
				PendingEffectiveDate:   pRow.PendingEffectiveDate,
				RoleTurn:               row.RoleTurn,
				NextRoleTurn:           pRow.NextRoleTurn,
			}
		} else {
			pref = TogetherPreferences{InspirationMode: row.SelectionMode, CaptureFormat: row.CaptureFormat, RoleTurn: row.RoleTurn, NextRoleTurn: row.RoleTurn}
		}

		if row.CaptureFormatLocked || (row.SelectionMode == SelectionChooseOneOf3 && row.SelectionLockedAt != nil) {
			alreadyConfirmed = row.SelectedByUserID != nil && *row.SelectedByUserID != userID
			out = rec
			return nil
		}
		if row.Status == StatusExpired || row.Status == StatusCancelled || !row.ExpiresAt.After(now) {
			errStatus = 409
			errMsg = "session_expired"
			return nil
		}

		var chosen *PromptCandidate
		if row.SelectionMode == SelectionRandom || row.SelectionMode == SelectionFree {
			if len(rec.Bundle.Shared) > 0 {
				c := rec.Bundle.Shared[0]
				chosen = &c
			}
		} else {
			chosen = findCandidate(rec.Bundle.Shared, choiceID)
			if chosen == nil {
				errStatus = 400
				errMsg = ErrInvalidCandidateChoice.Error()
				return nil
			}
		}

		if format == "single" || format == "halfFrame" || format == "doubleExposure" {
			row.CaptureFormat = format
		}
		if row.CaptureFormat == "" {
			row.CaptureFormat = "single"
		}
		fmtCopy := row.CaptureFormat
		row.ConfirmedCaptureFormat = &fmtCopy
		row.PromptLocked = true
		row.CaptureFormatLocked = true
		row.CaptureSchedule = ScheduleSameDay
		row.SelectionLockedAt = &now
		row.SelectedByUserID = &userID
		row.Status = StatusReady
		row.LifecycleState = LifecycleConfigured
		if chosen != nil {
			pBytes, _ := json.Marshal(chosen)
			assignments := buildParticipantAssignments(row.UserAID, row.UserBID, row.RoleTurn, ScheduleSameDay, *chosen)
			aBytes, _ := json.Marshal(assignments)
			row.PromptID = chosen.PromptID
			row.PromptTitle = chosen.PromptTitle
			row.PromptType = chosen.PromptType
			row.UserAChoiceID = &chosen.PromptID
			row.UserBChoiceID = &chosen.PromptID
			row.UserAPromptJSON = pBytes
			row.UserBPromptJSON = pBytes
			row.AssignmentsJSON = aBytes
		}
		row.Revision++
		row.UpdatedAt = now
		if err := tx.Save(&row).Error; err != nil {
			return err
		}
		out = row.toRecord()
		return nil
	})
	return out, pref, alreadyConfirmed, errStatus, errMsg, err
}

func needsRoleRotation(row sharedSessionFullDB, prompt *PromptCandidate) bool {
	if row.CaptureFormat == "halfFrame" || row.CaptureFormat == "doubleExposure" {
		return true
	}
	if prompt != nil {
		if prompt.PromptType == "colorPair" && prompt.ColorHexA != "" && prompt.ColorHexB != "" {
			return true
		}
		if prompt.FirstPrompt != "" && prompt.SecondPrompt != "" {
			return true
		}
	}
	return false
}

func (s *TogetherService) shootTogetherDB(
	ctx context.Context,
	sessionID, userID, requestedFormat, operationID string,
	captureFailed bool,
	now time.Time,
) (*togetherSessionRecord, TogetherPreferences, int, string, error) {
	var out *togetherSessionRecord
	var pref TogetherPreferences
	var errStatus int
	var errMsg string

	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var row sharedSessionFullDB
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ?", sessionID).
			First(&row).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				errStatus = 404
				errMsg = "session_not_found"
				return nil
			}
			return err
		}
		if row.UserAID != userID && row.UserBID != userID {
			errStatus = 404
			errMsg = "session_not_found"
			return nil
		}
		if row.Status == StatusExpired || row.Status == StatusCancelled {
			errStatus = 409
			errMsg = "session_expired"
			return nil
		}
		if row.SelectionLockedAt == nil && row.SelectionMode == SelectionChooseOneOf3 {
			errStatus = 409
			errMsg = "selection_not_confirmed"
			return nil
		}
		rec := row.toRecord()
		// For random / free modes, first shot atomically locks captureFormat if not yet locked.
		if !row.CaptureFormatLocked {
			chosenFmt := row.CaptureFormat
			if requestedFormat == "single" || requestedFormat == "halfFrame" || requestedFormat == "doubleExposure" {
				chosenFmt = requestedFormat
			}
			if chosenFmt == "" {
				chosenFmt = "single"
			}
			row.CaptureFormat = chosenFmt
			row.ConfirmedCaptureFormat = &chosenFmt
			row.CaptureFormatLocked = true
			row.PromptLocked = true
			if row.SelectedByUserID == nil {
				row.SelectedByUserID = &userID
			}
			if row.SelectionLockedAt == nil {
				row.SelectionLockedAt = &now
			}
			if rec.UserAPrompt != nil {
				assignments := buildParticipantAssignments(row.UserAID, row.UserBID, row.RoleTurn, ScheduleSameDay, *rec.UserAPrompt)
				aBytes, _ := json.Marshal(assignments)
				row.AssignmentsJSON = aBytes
			}
		}
		startsAt := row.CreatedAt
		if row.StartsAt != nil {
			startsAt = *row.StartsAt
		}
		isAcrossLegacy := row.CaptureSchedule == ScheduleAcrossDays && (row.UserAShotAt != nil || row.UserBShotAt != nil) && !now.Before(startsAt)
		if !isAcrossLegacy && !IsInSessionWindow(now, startsAt, row.ExpiresAt) {
			errStatus = 409
			errMsg = "session_expired"
			return nil
		}
		if userID == row.UserAID {
			if row.UserAShotAt != nil {
				if operationID != "" && row.UserAShootOpID != nil && *row.UserAShootOpID == operationID {
					var pRow togetherPreferencesDB
					_ = tx.Where("pairing_id = ?", row.PairingID).First(&pRow).Error
					out = row.toRecord()
					pref = TogetherPreferences{
						InspirationMode: pRow.InspirationMode,
						CaptureFormat:   pRow.CaptureFormat,
						RoleTurn:        row.RoleTurn,
						NextRoleTurn:    pRow.NextRoleTurn,
					}
					return nil
				}
				errStatus = 409
				errMsg = ErrAlreadyShot.Error()
				return nil
			}
			row.UserAShotAt = &now
			if operationID != "" {
				opCopy := operationID
				row.UserAShootOpID = &opCopy
			}
			row.UserACaptureFailed = captureFailed
		} else {
			if row.UserBShotAt != nil {
				if operationID != "" && row.UserBShootOpID != nil && *row.UserBShootOpID == operationID {
					var pRow togetherPreferencesDB
					_ = tx.Where("pairing_id = ?", row.PairingID).First(&pRow).Error
					out = row.toRecord()
					pref = TogetherPreferences{
						InspirationMode: pRow.InspirationMode,
						CaptureFormat:   pRow.CaptureFormat,
						RoleTurn:        row.RoleTurn,
						NextRoleTurn:    pRow.NextRoleTurn,
					}
					return nil
				}
				errStatus = 409
				errMsg = ErrAlreadyShot.Error()
				return nil
			}
			row.UserBShotAt = &now
			if operationID != "" {
				opCopy := operationID
				row.UserBShootOpID = &opCopy
			}
			row.UserBCaptureFailed = captureFailed
		}

		var pRow togetherPreferencesDB
		_ = tx.Clauses(clause.Locking{Strength: "UPDATE"}).Where("pairing_id = ?", row.PairingID).First(&pRow).Error
		if pRow.PairingID == "" {
			pRow = togetherPreferencesDB{
				PairingID:       row.PairingID,
				InspirationMode: row.SelectionMode,
				CaptureFormat:   row.CaptureFormat,
				NextRoleTurn:    row.RoleTurn,
				UpdatedAt:       now,
			}
		}

		if row.UserAShotAt != nil && row.UserBShotAt != nil {
			row.Status = StatusCompleted
			row.LifecycleState = LifecycleCompleted
			row.CompletedAt = &now
			if !row.RoleRotated && needsRoleRotation(row, rec.UserAPrompt) {
				row.RoleRotated = true
				if pRow.NextRoleTurn == "B" {
					pRow.NextRoleTurn = "A"
				} else {
					pRow.NextRoleTurn = "B"
				}
				pRow.UpdatedAt = now
				if err := tx.Save(&pRow).Error; err != nil {
					return err
				}
			}
		} else {
			row.Status = StatusWaitingPartner
			row.LifecycleState = LifecyclePartial
		}
		row.Revision++
		row.UpdatedAt = now
		if err := tx.Save(&row).Error; err != nil {
			return err
		}
		out = row.toRecord()
		pref = TogetherPreferences{
			InspirationMode:        pRow.InspirationMode,
			CaptureFormat:          pRow.CaptureFormat,
			PendingInspirationMode: pRow.PendingInspirationMode,
			PendingCaptureFormat:   pRow.PendingCaptureFormat,
			PendingEffectiveDate:   pRow.PendingEffectiveDate,
			RoleTurn:               row.RoleTurn,
			NextRoleTurn:           pRow.NextRoleTurn,
		}
		return nil
	})
	return out, pref, errStatus, errMsg, err
}

func (s *TogetherService) resetTogetherShutterDB(
	ctx context.Context,
	sessionID, userID string,
	expectedRevision int64,
	now time.Time,
) (*togetherSessionRecord, TogetherPreferences, int, string, error) {
	var out *togetherSessionRecord
	var pref TogetherPreferences
	var errStatus int
	var errMsg string

	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var row sharedSessionFullDB
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ?", sessionID).
			First(&row).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				errStatus = 404
				errMsg = "session_not_found"
				return nil
			}
			return err
		}
		if row.UserAID != userID && row.UserBID != userID {
			errStatus = 404
			errMsg = "session_not_found"
			return nil
		}
		if row.Status == StatusExpired || row.Status == StatusCancelled {
			errStatus = 409
			errMsg = "session_expired"
			return nil
		}

		myShot := row.UserAShotAt != nil
		if userID == row.UserBID {
			myShot = row.UserBShotAt != nil
		}
		if expectedRevision > 0 && row.Revision > expectedRevision && myShot {
			errStatus = 409
			errMsg = "stale_reset_request"
			return nil
		}

		var photoCount, ticketCount int64
		_ = tx.Table("shared_photos").Where("session_id = ? AND uploader_user_id = ? AND status <> 'deleted'", sessionID, userID).Count(&photoCount).Error
		_ = tx.Table("photo_upload_tickets").Where("session_id = ? AND uploader_user_id = ?", sessionID, userID).Count(&ticketCount).Error

		if !myShot && photoCount == 0 && ticketCount == 0 {
			var pRow togetherPreferencesDB
			_ = tx.Where("pairing_id = ?", row.PairingID).First(&pRow).Error
			out = row.toRecord()
			pref = TogetherPreferences{
				InspirationMode: pRow.InspirationMode,
				CaptureFormat:   pRow.CaptureFormat,
				RoleTurn:        row.RoleTurn,
				NextRoleTurn:    pRow.NextRoleTurn,
			}
			return nil
		}

		if err := tx.Exec("DELETE FROM shared_artworks WHERE session_id = ?", sessionID).Error; err != nil {
			return err
		}
		if err := tx.Exec("DELETE FROM shared_photos WHERE session_id = ? AND uploader_user_id = ?", sessionID, userID).Error; err != nil {
			return err
		}
		if err := tx.Exec("DELETE FROM photo_upload_tickets WHERE session_id = ? AND uploader_user_id = ?", sessionID, userID).Error; err != nil {
			return err
		}

		if userID == row.UserAID {
			row.UserAShotAt = nil
			row.UserAShootOpID = nil
			row.UserACaptureFailed = false
		} else {
			row.UserBShotAt = nil
			row.UserBShootOpID = nil
			row.UserBCaptureFailed = false
		}
		row.CompletedAt = nil
		if row.UserAShotAt != nil || row.UserBShotAt != nil {
			row.Status = StatusWaitingPartner
			row.LifecycleState = LifecyclePartial
		} else if row.SelectionLockedAt != nil {
			row.Status = StatusReady
			row.LifecycleState = LifecycleAvailable
		} else {
			row.Status = StatusReady
			row.LifecycleState = LifecycleAvailable
		}
		row.Revision++
		row.UpdatedAt = now
		if err := tx.Save(&row).Error; err != nil {
			return err
		}

		var pRow togetherPreferencesDB
		_ = tx.Where("pairing_id = ?", row.PairingID).First(&pRow).Error
		out = row.toRecord()
		pref = TogetherPreferences{
			InspirationMode:        pRow.InspirationMode,
			CaptureFormat:          pRow.CaptureFormat,
			PendingInspirationMode: pRow.PendingInspirationMode,
			PendingCaptureFormat:   pRow.PendingCaptureFormat,
			PendingEffectiveDate:   pRow.PendingEffectiveDate,
			RoleTurn:               row.RoleTurn,
			NextRoleTurn:           pRow.NextRoleTurn,
		}
		return nil
	})
	return out, pref, errStatus, errMsg, err
}

func (s *TogetherService) resetTogetherPromptDB(
	ctx context.Context,
	sessionID, userID string,
	now time.Time,
) (*togetherSessionRecord, TogetherPreferences, int, string, error) {
	var out *togetherSessionRecord
	var pref TogetherPreferences
	var errStatus int
	var errMsg string

	err := s.db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		var row sharedSessionFullDB
		if err := tx.Clauses(clause.Locking{Strength: "UPDATE"}).
			Where("id = ?", sessionID).
			First(&row).Error; err != nil {
			if errors.Is(err, gorm.ErrRecordNotFound) {
				errStatus = 404
				errMsg = "session_not_found"
				return nil
			}
			return err
		}
		if row.UserAID != userID && row.UserBID != userID {
			errStatus = 404
			errMsg = "session_not_found"
			return nil
		}
		if row.Status == StatusExpired || row.Status == StatusCancelled {
			errStatus = 409
			errMsg = "session_expired"
			return nil
		}
		var photoCount int64
		if err := tx.Raw("SELECT COUNT(*) FROM shared_photos WHERE session_id = ? AND status <> 'deleted'", sessionID).Scan(&photoCount).Error; err != nil {
			return err
		}
		if row.UserAShotAt != nil || row.UserBShotAt != nil || photoCount > 0 {
			errStatus = 409
			errMsg = "both_shutters_must_be_reset"
			return nil
		}

		newSeed := row.SharedSeed + 1
		if newSeed <= 0 {
			newSeed = now.UnixNano() & 0x7fffffff
		}
		var bundle TogetherCandidateBundle
		switch row.SelectionMode {
		case SelectionRandom:
			bundle.Shared = DrawCandidatesForFormat(newSeed, "random", row.CaptureFormat, 1)
		case SelectionFree:
			bundle.Shared = []PromptCandidate{{PromptID: "free", PromptTitle: "无题", EnglishTitle: "UNTITLED", PromptType: "free", CatalogVersion: "1"}}
		default:
			bundle.Shared = DrawCandidatesForFormat(newSeed, "threeChoice", row.CaptureFormat, 3)
		}
		cBytes, _ := json.Marshal(bundle)

		row.SharedSeed = newSeed
		row.CandidatesJSON = cBytes
		row.SelectionLockedAt = nil
		row.PromptLocked = false
		row.CaptureFormatLocked = false
		row.SelectedByUserID = nil
		row.ConfirmedCaptureFormat = nil
		row.UserAChoiceID = nil
		row.UserBChoiceID = nil
		row.UserAPromptJSON = nil
		row.UserBPromptJSON = nil
		row.AssignmentsJSON = []byte("[]")
		row.PromptID = ""
		row.PromptTitle = ""
		row.PromptType = ""
		row.Status = StatusReady
		row.LifecycleState = LifecycleAvailable
		row.Revision++
		row.UpdatedAt = now

		if err := tx.Exec("DELETE FROM together_daily_prompt_locks WHERE pairing_id = ? AND session_date = ?", row.PairingID, row.SessionDate).Error; err != nil {
			return err
		}
		if err := tx.Save(&row).Error; err != nil {
			return err
		}

		var pRow togetherPreferencesDB
		_ = tx.Where("pairing_id = ?", row.PairingID).First(&pRow).Error
		out = row.toRecord()
		pref = TogetherPreferences{
			InspirationMode:        pRow.InspirationMode,
			CaptureFormat:          pRow.CaptureFormat,
			PendingInspirationMode: pRow.PendingInspirationMode,
			PendingCaptureFormat:   pRow.PendingCaptureFormat,
			PendingEffectiveDate:   pRow.PendingEffectiveDate,
			RoleTurn:               row.RoleTurn,
			NextRoleTurn:           pRow.NextRoleTurn,
		}
		return nil
	})
	return out, pref, errStatus, errMsg, err
}
