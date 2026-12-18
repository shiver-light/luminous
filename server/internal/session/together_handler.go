package session

import (
	"context"
	"encoding/json"
	"log/slog"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/middleware"
	"github.com/luminous-photo/luminous/server/internal/push"
	"gorm.io/gorm"
)

type TogetherCandidateBundle struct {
	Shared []PromptCandidate `json:"shared,omitempty"`
	UserA  []PromptCandidate `json:"userA,omitempty"`
	UserB  []PromptCandidate `json:"userB,omitempty"`
}

type TogetherParticipantServerStatus struct {
	ShutterConsumed bool `json:"shutterConsumed"`
	PhotoUploaded   bool `json:"photoUploaded"`
	CaptureFailed   bool `json:"captureFailed"`
}

type TogetherRevealServerStatus struct {
	Ready         bool    `json:"ready"`
	FinalRevealAt *string `json:"finalRevealAt,omitempty"`
}

type TogetherSessionView struct {
	SessionID          string            `json:"sessionId"`
	PairingID          string            `json:"pairingId"`
	SessionDate        string            `json:"sessionDate"`
	InitiatorUserID    string            `json:"initiatorUserId"`
	UserAID            string            `json:"userAId"`
	UserBID            string            `json:"userBId"`
	CaptureFormat          string                  `json:"captureFormat"`
	ConfirmedCaptureFormat *string                 `json:"confirmedCaptureFormat,omitempty"`
	PromptLocked           bool                    `json:"promptLocked"`
	CaptureFormatLocked    bool                    `json:"captureFormatLocked"`
	SelectionLocked        bool                    `json:"selectionLocked"`
	CaptureSchedule        string                  `json:"captureSchedule"`
	SelectionMode      string                  `json:"selectionMode"`
	ScheduleKind       string                  `json:"scheduleKind"`
	Status             string                  `json:"status"`
	LifecycleState     string                  `json:"lifecycleState"`
	Revision           int64                   `json:"revision"`
	StartsAt           string                  `json:"startsAt"`
	ExpiresAt          string                  `json:"expiresAt"`
	SharedSeed         int64                   `json:"sharedSeed"`
	MyCandidates       []PromptCandidate       `json:"myCandidates,omitempty"`
	MyChoiceID         *string                 `json:"myChoiceId"`
	SelectedByUserID   *string                 `json:"selectedByUserId,omitempty"`
	AlreadyConfirmed   bool                    `json:"alreadyConfirmed,omitempty"`
	Assignments        []ParticipantAssignment `json:"assignments,omitempty"`
	RoleTurn           string                  `json:"roleTurn"`
	PartnerHasChosen   bool                    `json:"partnerHasChosen"`
	PartnerEligible    *bool             `json:"partnerEligible,omitempty"`
	EligibilitySummary string            `json:"eligibilitySummary"`
	SelectionLockedAt  *string           `json:"selectionLockedAt"`
	MyResolvedPrompt   *PromptCandidate  `json:"myResolvedPrompt"`
	ConflictResolvedBy *string           `json:"conflictResolvedBy"`
	DeciderTurn        string            `json:"deciderTurn"`
	UserAShotAt        *string                          `json:"userAShotAt"`
	UserBShotAt        *string                          `json:"userBShotAt"`
	CompletedAt        *string                          `json:"completedAt"`
	MyStatus           *TogetherParticipantServerStatus `json:"myStatus,omitempty"`
	PartnerStatus      *TogetherParticipantServerStatus `json:"partnerStatus,omitempty"`
	RevealStatus       *TogetherRevealServerStatus      `json:"revealStatus,omitempty"`
}

type TogetherCreateInput struct {
	UserID        string
	SessionDate   string
	Timezone      string
	CaptureFormat string
	SelectionMode string
	ScheduleKind  string
	Eligible      *bool
	Now           time.Time
}

type TogetherService struct {
	mu           sync.Mutex
	db           *gorm.DB
	cadences     map[string]*CadenceState
	preferences  map[string]*TogetherPreferences
	dailyLocks   map[string]*dailyPromptLock
	sessions     map[string]*togetherSessionRecord
	pairingUsers map[string][2]string
	now          func() time.Time
}

type dailyPromptLock struct {
	PairingID     string
	SessionDate   string
	SelectionMode string
	SharedSeed    int64
	Bundle        TogetherCandidateBundle
}

type togetherSessionRecord struct {
	SessionID          string
	PairingID          string
	SessionDate        string
	InitiatorUserID    string
	UserAID            string
	UserBID            string
	CaptureFormat          string
	ConfirmedCaptureFormat *string
	PromptLocked           bool
	CaptureFormatLocked    bool
	CaptureSchedule        string
	SelectionMode      string
	ScheduleKind       string
	Status             string
	LifecycleState     string
	Revision           int64
	StartsAt           time.Time
	ExpiresAt          time.Time
	SharedSeed         int64
	Bundle             TogetherCandidateBundle
	UserAEligible      *bool
	UserBEligible      *bool
	UserAChoiceID      *string
	UserBChoiceID      *string
	SelectedByUserID   *string
	Assignments        []ParticipantAssignment
	RoleRotated        bool
	UserAPrompt        *PromptCandidate
	UserBPrompt        *PromptCandidate
	SelectionLockedAt  *time.Time
	ConflictResolvedBy *string
	UserAShotAt        *time.Time
	UserBShotAt        *time.Time
	UserAShootOpID     *string
	UserBShootOpID     *string
	UserACaptureFailed bool
	UserBCaptureFailed bool
	UserAWithdrewAt    *time.Time
	UserBWithdrewAt    *time.Time
	CancelledAt        *time.Time
	CompletedAt        *time.Time
}

func NewTogetherService(now func() time.Time) *TogetherService {
	if now == nil {
		now = func() time.Time { return time.Now().UTC() }
	}
	return &TogetherService{
		cadences:     make(map[string]*CadenceState),
		preferences:  make(map[string]*TogetherPreferences),
		dailyLocks:   make(map[string]*dailyPromptLock),
		sessions:     make(map[string]*togetherSessionRecord),
		pairingUsers: make(map[string][2]string),
		now:          now,
	}
}

func (s *TogetherService) LookupSessionMeta(ctx context.Context, sessionID string) (string, string, int64, bool) {
	if s.db != nil {
		var row struct {
			CaptureFormat string `gorm:"column:capture_format"`
			SessionDate   string `gorm:"column:session_date"`
			Revision      int64  `gorm:"column:revision"`
		}
		err := s.db.WithContext(ctx).Table("shared_sessions").
			Select("capture_format, session_date, revision").
			Where("id = ?", sessionID).
			Take(&row).Error
		if err != nil {
			return "", "", 0, false
		}
		return row.CaptureFormat, row.SessionDate, row.Revision, true
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	rec, ok := s.sessions[sessionID]
	if !ok {
		return "", "", 0, false
	}
	return rec.CaptureFormat, rec.SessionDate, rec.Revision, true
}

func (s *TogetherService) ResolveSessionAccess(sessionID, userID string) (string, bool, bool) {
	if s.db != nil {
		return s.resolveSessionAccessDB(context.Background(), sessionID, userID)
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	rec, ok := s.sessions[sessionID]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		return "", false, false
	}
	expired := rec.Status == StatusExpired || rec.Status == StatusCancelled
	return rec.PairingID, expired, true
}

type PairingResolver func(ctx context.Context, userID string) (pairingID string, userA string, userB string, ok bool)

type TogetherHandler struct {
	svc        *TogetherService
	resolve    PairingResolver
	dispatcher push.PartnerEventDispatcher
}

func NewTogetherHandler(svc *TogetherService, resolve PairingResolver) *TogetherHandler {
	return &TogetherHandler{
		svc:        svc,
		resolve:    resolve,
		dispatcher: push.NoopDispatcher{},
	}
}

func (h *TogetherHandler) SetDispatcher(d push.PartnerEventDispatcher) {
	if d == nil {
		h.dispatcher = push.NoopDispatcher{}
		return
	}
	h.dispatcher = d
}

func (h *TogetherHandler) emitPartnerEvent(ctx context.Context, actorUserID string, rec *togetherSessionRecord, eventType, promptTitle string, now time.Time) {
	if h.dispatcher == nil || rec == nil {
		return
	}
	partnerID := rec.UserBID
	if actorUserID == rec.UserBID {
		partnerID = rec.UserAID
	}
	if partnerID == "" || partnerID == actorUserID {
		return
	}
	ev := push.NewPartnerEvent(eventType, rec.PairingID, rec.SessionID, rec.Revision, rec.SessionDate, promptTitle, "", now)
	if err := h.dispatcher.EmitPartnerEvent(ctx, partnerID, ev); err != nil {
		slog.Warn("emit_partner_event_failed", slog.String("event_type", eventType), slog.String("error", err.Error()))
	}
}

func (h *TogetherHandler) GetCadence(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	pairingID, _, _, ok := h.resolve(c.Request.Context(), userID)
	if !ok {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "no_active_pairing", "requestId": middleware.GetRequestID(c)})
		return
	}
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	state := h.svc.ensureCadenceLocked(pairingID)
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": state, "requestId": middleware.GetRequestID(c)})
}

func (h *TogetherHandler) GetCurrentTogether(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	pairingID, _, _, ok := h.resolve(c.Request.Context(), userID)
	if !ok {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "no_active_pairing", "requestId": middleware.GetRequestID(c)})
		return
	}
	date := strings.TrimSpace(c.Query("date"))
	now := h.svc.now().UTC()
	if h.svc.db != nil {
		rec, pref, err := h.svc.getCurrentTogetherDB(c.Request.Context(), pairingID, date, now)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "query_failed", "requestId": middleware.GetRequestID(c)})
			return
		}
		if rec == nil {
			c.JSON(http.StatusOK, gin.H{"code": 0, "data": nil, "requestId": middleware.GetRequestID(c)})
			return
		}
		view := rec.viewForUser(userID, pref.RoleTurn)
		view.RoleTurn = pref.RoleTurn
		h.enrichViewProgress(c.Request.Context(), &view, userID, now)
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
		return
	}
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	cadence := h.svc.ensureCadenceLocked(pairingID)
	for _, rec := range h.svc.sessions {
		if rec.PairingID != pairingID {
			continue
		}
		if date != "" && rec.SessionDate != date {
			continue
		}
		if rec.Status == StatusCancelled || rec.Status == StatusExpired || !rec.ExpiresAt.After(now) {
			continue
		}
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": rec.viewForUser(userID, cadence.DeciderTurn), "requestId": middleware.GetRequestID(c)})
		return
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": nil, "requestId": middleware.GetRequestID(c)})
}

type cadenceRequest struct {
	CadenceMode    string `json:"cadenceMode"`
	CadenceWeekday *int   `json:"cadenceWeekday"`
	Confirm        bool   `json:"confirm"`
}

func (h *TogetherHandler) UpdateCadence(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	pairingID, _, _, ok := h.resolve(c.Request.Context(), userID)
	if !ok {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "no_active_pairing", "requestId": middleware.GetRequestID(c)})
		return
	}
	var req cadenceRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_request_body", "requestId": middleware.GetRequestID(c)})
		return
	}
	switch req.CadenceMode {
	case CadenceOccasional, CadenceDaily, CadenceWeekly, CadenceWeekend:
	default:
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_cadence_mode", "requestId": middleware.GetRequestID(c)})
		return
	}

	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	state := h.svc.ensureCadenceLocked(pairingID)
	if req.Confirm && state.PendingCadenceMode != nil && state.PendingByUserID != nil && *state.PendingByUserID != userID {
		state.CadenceMode = *state.PendingCadenceMode
		state.CadenceWeekday = state.PendingCadenceWeekday
		state.PendingCadenceMode = nil
		state.PendingCadenceWeekday = nil
		state.PendingByUserID = nil
	} else {
		mode := req.CadenceMode
		state.PendingCadenceMode = &mode
		state.PendingCadenceWeekday = req.CadenceWeekday
		state.PendingByUserID = &userID
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": state, "requestId": middleware.GetRequestID(c)})
}

type togetherCreateRequest struct {
	SessionDate   string `json:"sessionDate"`
	Timezone      string `json:"timezone"`
	CaptureFormat string `json:"captureFormat"`
	SelectionMode string `json:"selectionMode"`
	ScheduleKind  string `json:"scheduleKind"`
	Eligible      *bool  `json:"eligible"`
}

func (h *TogetherHandler) CreateTogether(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	pairingID, userA, userB, ok := h.resolve(c.Request.Context(), userID)
	if !ok {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "no_active_pairing", "requestId": middleware.GetRequestID(c)})
		return
	}
	var req togetherCreateRequest
	if err := c.ShouldBindJSON(&req); err != nil || !isValidDateKey(strings.TrimSpace(req.SessionDate)) {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_request_body", "requestId": middleware.GetRequestID(c)})
		return
	}
	tz := strings.TrimSpace(req.Timezone)
	if tz == "" {
		tz = "UTC"
	}
	startsAt, expiresAt, err := ComputeSessionWindow(strings.TrimSpace(req.SessionDate), tz)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_timezone", "requestId": middleware.GetRequestID(c)})
		return
	}
	format := strings.TrimSpace(req.CaptureFormat)
	if format == "" {
		format = "halfFrame"
	}
	selMode := strings.TrimSpace(req.SelectionMode)
	if selMode == "" {
		selMode = SelectionThreeChoice
	}
	if selMode == SelectionPickForPartner && format != "halfFrame" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": ErrPickForPartnerRequiresHalfFrame.Error(), "requestId": middleware.GetRequestID(c)})
		return
	}
	sched := strings.TrimSpace(req.ScheduleKind)
	if sched == "" {
		sched = ScheduleToday
	}

	now := h.svc.now().UTC()
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	h.svc.pairingUsers[pairingID] = [2]string{userA, userB}

	// Return active non-cancelled, non-expired session for (pairing, date) if one exists
	for _, existing := range h.svc.sessions {
		if existing.PairingID == pairingID && existing.SessionDate == req.SessionDate &&
			existing.Status != StatusCancelled && existing.Status != StatusExpired && existing.ExpiresAt.After(now) {
			cadence := h.svc.ensureCadenceLocked(pairingID)
			c.JSON(http.StatusOK, gin.H{"code": 0, "data": existing.viewForUser(userID, cadence.DeciderTurn), "requestId": middleware.GetRequestID(c)})
			return
		}
	}

	lockKey := pairingID + ":" + req.SessionDate
	lock := h.svc.dailyLocks[lockKey]
	if lock == nil {
		seed, _ := resolveSeed(nil)
		bundle := TogetherCandidateBundle{}
		switch selMode {
		case SelectionRandom:
			bundle.Shared = DrawCandidates(seed, "random", 1)
		case SelectionFree:
			bundle.Shared = []PromptCandidate{{PromptID: "free", PromptTitle: "自由拍摄", PromptType: "free", CatalogVersion: "1.0"}}
		case SelectionThreeChoice:
			bundle.Shared = DrawCandidates(seed, "threeChoice", 3)
		case SelectionPickForPartner:
			bundle.UserA = DrawCandidates(seed, "pickForPartner:A", 3)
			bundle.UserB = DrawCandidates(seed, "pickForPartner:B", 3)
		}
		lock = &dailyPromptLock{
			PairingID:     pairingID,
			SessionDate:   req.SessionDate,
			SelectionMode: selMode,
			SharedSeed:    seed,
			Bundle:        bundle,
		}
		h.svc.dailyLocks[lockKey] = lock
	}

	id, _ := auth.NewUUIDv4()
	rec := &togetherSessionRecord{
		SessionID:       id,
		PairingID:       pairingID,
		SessionDate:     req.SessionDate,
		InitiatorUserID: userID,
		UserAID:         userA,
		UserBID:         userB,
		CaptureFormat:   format,
		SelectionMode:   lock.SelectionMode,
		ScheduleKind:    sched,
		Status:          StatusWaitingPartner,
		Revision:        1,
		StartsAt:        startsAt,
		ExpiresAt:       expiresAt,
		SharedSeed:      lock.SharedSeed,
		Bundle:          lock.Bundle,
	}
	if userID == userA {
		rec.UserAEligible = req.Eligible
	} else {
		rec.UserBEligible = req.Eligible
	}
	if lock.SelectionMode == SelectionRandom || lock.SelectionMode == SelectionFree {
		if len(lock.Bundle.Shared) > 0 {
			p := lock.Bundle.Shared[0]
			rec.UserAPrompt = &p
			rec.UserBPrompt = &p
		}
	}
	h.svc.sessions[id] = rec
	cadence := h.svc.ensureCadenceLocked(pairingID)
	c.JSON(http.StatusCreated, gin.H{"code": 0, "data": rec.viewForUser(userID, cadence.DeciderTurn), "requestId": middleware.GetRequestID(c)})
}

type eligibilityRequest struct {
	Eligible bool `json:"eligible"`
}

func (h *TogetherHandler) ReportEligibility(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	rec, ok := h.svc.sessions[c.Param("id")]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found", "requestId": middleware.GetRequestID(c)})
		return
	}
	var req eligibilityRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_request_body", "requestId": middleware.GetRequestID(c)})
		return
	}
	if userID == rec.UserAID {
		rec.UserAEligible = &req.Eligible
	} else {
		rec.UserBEligible = &req.Eligible
	}
	if rec.UserAEligible != nil && rec.UserBEligible != nil && *rec.UserAEligible && *rec.UserBEligible {
		if rec.SelectionMode == SelectionRandom || rec.SelectionMode == SelectionFree {
			now := h.svc.now().UTC()
			rec.SelectionLockedAt = &now
			rec.Status = StatusReady
		}
	}
	rec.Revision++
	cadence := h.svc.ensureCadenceLocked(rec.PairingID)
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": rec.viewForUser(userID, cadence.DeciderTurn), "requestId": middleware.GetRequestID(c)})
}

type selectionRequest struct {
	ChoiceID         string `json:"choiceId"`
	ExpectedRevision *int64 `json:"expectedRevision"`
}

func (h *TogetherHandler) SubmitSelection(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	var req selectionRequest
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.ChoiceID) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_request_body", "requestId": middleware.GetRequestID(c)})
		return
	}
	choiceID := strings.TrimSpace(req.ChoiceID)
	now := h.svc.now().UTC()

	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	rec, ok := h.svc.sessions[c.Param("id")]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found", "requestId": middleware.GetRequestID(c)})
		return
	}
	if rec.Status == StatusExpired || rec.Status == StatusCancelled || !rec.ExpiresAt.After(now) {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "session_expired", "requestId": middleware.GetRequestID(c)})
		return
	}
	if req.ExpectedRevision != nil && *req.ExpectedRevision != rec.Revision {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": ErrRevisionConflict.Error(), "requestId": middleware.GetRequestID(c)})
		return
	}

	allowed := rec.candidatesForUser(userID)
	var chosenCandidate *PromptCandidate
	for i := range allowed {
		if allowed[i].PromptID == choiceID {
			chosenCandidate = &allowed[i]
			break
		}
	}
	if chosenCandidate == nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": ErrInvalidCandidateChoice.Error(), "requestId": middleware.GetRequestID(c)})
		return
	}

	cadence := h.svc.ensureCadenceLocked(rec.PairingID)
	if userID == rec.UserAID {
		if rec.UserAChoiceID != nil {
			if *rec.UserAChoiceID == choiceID {
				c.JSON(http.StatusOK, gin.H{"code": 0, "data": rec.viewForUser(userID, cadence.DeciderTurn), "requestId": middleware.GetRequestID(c)})
				return
			}
			c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": ErrSelectionAlreadySubmitted.Error(), "requestId": middleware.GetRequestID(c)})
			return
		}
		rec.UserAChoiceID = &choiceID
	} else {
		if rec.UserBChoiceID != nil {
			if *rec.UserBChoiceID == choiceID {
				c.JSON(http.StatusOK, gin.H{"code": 0, "data": rec.viewForUser(userID, cadence.DeciderTurn), "requestId": middleware.GetRequestID(c)})
				return
			}
			c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": ErrSelectionAlreadySubmitted.Error(), "requestId": middleware.GetRequestID(c)})
			return
		}
		rec.UserBChoiceID = &choiceID
	}

	if rec.UserAChoiceID != nil && rec.UserBChoiceID != nil {
		rec.lockSelectionLocked(now, cadence.DeciderTurn)
	}
	rec.Revision++
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": rec.viewForUser(userID, cadence.DeciderTurn), "requestId": middleware.GetRequestID(c)})
}

func (h *TogetherHandler) CancelSession(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	now := h.svc.now().UTC()
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	rec, ok := h.svc.sessions[c.Param("id")]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found", "requestId": middleware.GetRequestID(c)})
		return
	}
	if rec.UserAShotAt != nil || rec.UserBShotAt != nil {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": ErrCannotCancelAfterShot.Error(), "requestId": middleware.GetRequestID(c)})
		return
	}
	rec.Status = StatusCancelled
	rec.CancelledAt = &now
	rec.Revision++
	cadence := h.svc.ensureCadenceLocked(rec.PairingID)
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": rec.viewForUser(userID, cadence.DeciderTurn), "requestId": middleware.GetRequestID(c)})
}

func (h *TogetherHandler) WithdrawSession(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	now := h.svc.now().UTC()
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	rec, ok := h.svc.sessions[c.Param("id")]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found", "requestId": middleware.GetRequestID(c)})
		return
	}
	callerShot := (userID == rec.UserAID && rec.UserAShotAt != nil) || (userID == rec.UserBID && rec.UserBShotAt != nil)
	partnerShot := (userID == rec.UserAID && rec.UserBShotAt != nil) || (userID == rec.UserBID && rec.UserAShotAt != nil)
	if callerShot || !partnerShot {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": ErrCannotWithdraw.Error(), "requestId": middleware.GetRequestID(c)})
		return
	}
	if userID == rec.UserAID {
		rec.UserAWithdrewAt = &now
	} else {
		rec.UserBWithdrewAt = &now
	}
	rec.Status = StatusCancelled
	rec.Revision++
	cadence := h.svc.ensureCadenceLocked(rec.PairingID)
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": rec.viewForUser(userID, cadence.DeciderTurn), "requestId": middleware.GetRequestID(c)})
}

func (h *TogetherHandler) enrichViewProgress(ctx context.Context, view *TogetherSessionView, userID string, now time.Time) {
	if view == nil || h.svc.db == nil {
		return
	}
	var photos []struct {
		UploaderUserID string    `gorm:"column:uploader_user_id"`
		RevealAt       time.Time `gorm:"column:reveal_at"`
		ExpiresAt      time.Time `gorm:"column:expires_at"`
		Status         string    `gorm:"column:status"`
	}
	if err := h.svc.db.WithContext(ctx).
		Table("shared_photos").
		Select("uploader_user_id, reveal_at, expires_at, status").
		Where("session_id = ? AND status <> ?", view.SessionID, "deleted").
		Find(&photos).Error; err != nil {
		return
	}
	var aUploaded, bUploaded bool
	var maxReveal time.Time
	hasReveal := false
	for _, p := range photos {
		if p.Status == "expired" || !p.ExpiresAt.After(now) {
			continue
		}
		if p.UploaderUserID == view.UserAID {
			aUploaded = true
		} else if p.UploaderUserID == view.UserBID {
			bUploaded = true
		}
		if !hasReveal || p.RevealAt.After(maxReveal) {
			maxReveal = p.RevealAt
			hasReveal = true
		}
	}
	isA := userID == view.UserAID
	if view.MyStatus != nil {
		if isA {
			view.MyStatus.PhotoUploaded = aUploaded
		} else {
			view.MyStatus.PhotoUploaded = bUploaded
		}
	}
	if view.PartnerStatus != nil {
		if isA {
			view.PartnerStatus.PhotoUploaded = bUploaded
		} else {
			view.PartnerStatus.PhotoUploaded = aUploaded
		}
	}
	if aUploaded && bUploaded && view.UserAShotAt != nil && view.UserBShotAt != nil && hasReveal {
		finalStr := maxReveal.UTC().Format(time.RFC3339)
		ready := view.Status != StatusExpired && view.Status != StatusCancelled && !maxReveal.After(now)
		view.RevealStatus = &TogetherRevealServerStatus{
			Ready:         ready,
			FinalRevealAt: &finalStr,
		}
	} else {
		view.RevealStatus = &TogetherRevealServerStatus{Ready: false}
	}
}

func (h *TogetherHandler) ShootTogether(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	now := h.svc.now().UTC()
	var shootReq struct {
		CaptureFormat string `json:"captureFormat"`
		OperationID   string `json:"operationId"`
		CaptureFailed bool   `json:"captureFailed"`
	}
	_ = c.ShouldBindJSON(&shootReq)
	opID := strings.TrimSpace(shootReq.OperationID)
	if h.svc.db != nil {
		rec, pref, errStatus, errMsg, err := h.svc.shootTogetherDB(c.Request.Context(), c.Param("id"), userID, strings.TrimSpace(shootReq.CaptureFormat), opID, shootReq.CaptureFailed, now)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "shoot_failed", "requestId": middleware.GetRequestID(c)})
			return
		}
		if errStatus != 0 {
			c.JSON(errStatus, gin.H{"code": 10000 + errStatus, "message": errMsg, "requestId": middleware.GetRequestID(c)})
			return
		}
		view := rec.viewForUser(userID, pref.RoleTurn)
		view.RoleTurn = pref.RoleTurn
		h.enrichViewProgress(c.Request.Context(), &view, userID, now)
		h.emitPartnerEvent(c.Request.Context(), userID, rec, push.EventPartnerCaptured, "", now)
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
		return
	}
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	rec, ok := h.svc.sessions[c.Param("id")]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found", "requestId": middleware.GetRequestID(c)})
		return
	}
	if rec.Status == StatusExpired || rec.Status == StatusCancelled {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "session_expired", "requestId": middleware.GetRequestID(c)})
		return
	}
	isAcrossSecondTurn := rec.CaptureSchedule == ScheduleAcrossDays && (rec.UserAShotAt != nil || rec.UserBShotAt != nil) && !now.Before(rec.StartsAt)
	if !isAcrossSecondTurn && !IsInSessionWindow(now, rec.StartsAt, rec.ExpiresAt) {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "session_expired", "requestId": middleware.GetRequestID(c)})
		return
	}
	if userID == rec.UserAID {
		if rec.UserAShotAt != nil {
			if opID != "" && rec.UserAShootOpID != nil && *rec.UserAShootOpID == opID {
				cadence := h.svc.ensureCadenceLocked(rec.PairingID)
				pref := h.svc.ensurePreferencesLocked(rec.PairingID)
				view := rec.viewForUser(userID, cadence.DeciderTurn)
				view.RoleTurn = pref.RoleTurn
				c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
				return
			}
			c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": ErrAlreadyShot.Error(), "requestId": middleware.GetRequestID(c)})
			return
		}
		rec.UserAShotAt = &now
		if opID != "" {
			opCopy := opID
			rec.UserAShootOpID = &opCopy
		}
		rec.UserACaptureFailed = shootReq.CaptureFailed
	} else {
		if rec.UserBShotAt != nil {
			if opID != "" && rec.UserBShootOpID != nil && *rec.UserBShootOpID == opID {
				cadence := h.svc.ensureCadenceLocked(rec.PairingID)
				pref := h.svc.ensurePreferencesLocked(rec.PairingID)
				view := rec.viewForUser(userID, cadence.DeciderTurn)
				view.RoleTurn = pref.RoleTurn
				c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
				return
			}
			c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": ErrAlreadyShot.Error(), "requestId": middleware.GetRequestID(c)})
			return
		}
		rec.UserBShotAt = &now
		if opID != "" {
			opCopy := opID
			rec.UserBShootOpID = &opCopy
		}
		rec.UserBCaptureFailed = shootReq.CaptureFailed
	}
	cadence := h.svc.ensureCadenceLocked(rec.PairingID)
	if rec.UserAShotAt != nil && rec.UserBShotAt != nil {
		rec.Status = StatusCompleted
		rec.LifecycleState = LifecycleCompleted
		rec.CompletedAt = &now
		if rec.ConflictResolvedBy != nil {
			if cadence.DeciderTurn == "A" {
				cadence.DeciderTurn = "B"
			} else {
				cadence.DeciderTurn = "A"
			}
		}
		if !rec.RoleRotated && (rec.CaptureFormat == "halfFrame" || rec.CaptureFormat == "doubleExposure" || (rec.UserAPrompt != nil && rec.UserAPrompt.FirstPrompt != "")) {
			pref := h.svc.ensurePreferencesLocked(rec.PairingID)
			if pref.RoleTurn == "A" {
				pref.RoleTurn = "B"
			} else {
				pref.RoleTurn = "A"
			}
			rec.RoleRotated = true
		}
	} else {
		rec.Status = StatusInProgress
		rec.LifecycleState = LifecyclePartial
	}
	rec.Revision++
	pref := h.svc.ensurePreferencesLocked(rec.PairingID)
	view := rec.viewForUser(userID, cadence.DeciderTurn)
	view.RoleTurn = pref.RoleTurn
	h.emitPartnerEvent(c.Request.Context(), userID, rec, push.EventPartnerCaptured, "", now)
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
}

func (h *TogetherHandler) ResetTogetherShutter(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	now := h.svc.now().UTC()
	var resetReq struct {
		OperationID      string `json:"operationId"`
		ExpectedRevision int64  `json:"expectedRevision"`
	}
	_ = c.ShouldBindJSON(&resetReq)
	if h.svc.db != nil {
		rec, pref, errStatus, errMsg, err := h.svc.resetTogetherShutterDB(c.Request.Context(), c.Param("id"), userID, resetReq.ExpectedRevision, now)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "reset_shutter_failed", "requestId": middleware.GetRequestID(c)})
			return
		}
		if errStatus != 0 {
			c.JSON(errStatus, gin.H{"code": 10000 + errStatus, "message": errMsg, "requestId": middleware.GetRequestID(c)})
			return
		}
		view := rec.viewForUser(userID, pref.RoleTurn)
		view.RoleTurn = pref.RoleTurn
		h.enrichViewProgress(c.Request.Context(), &view, userID, now)
		h.emitPartnerEvent(c.Request.Context(), userID, rec, push.EventPartnerShutterReset, "", now)
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
		return
	}
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	rec, ok := h.svc.sessions[c.Param("id")]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found", "requestId": middleware.GetRequestID(c)})
		return
	}
	myShot := rec.UserAShotAt != nil
	if userID == rec.UserBID {
		myShot = rec.UserBShotAt != nil
	}
	if resetReq.ExpectedRevision > 0 && rec.Revision > resetReq.ExpectedRevision && myShot {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "stale_reset_request", "requestId": middleware.GetRequestID(c)})
		return
	}
	if !myShot {
		pref := h.svc.ensurePreferencesLocked(rec.PairingID)
		view := rec.viewForUser(userID, pref.RoleTurn)
		view.RoleTurn = pref.RoleTurn
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
		return
	}
	if userID == rec.UserAID {
		rec.UserAShotAt = nil
		rec.UserAShootOpID = nil
		rec.UserACaptureFailed = false
	} else {
		rec.UserBShotAt = nil
		rec.UserBShootOpID = nil
		rec.UserBCaptureFailed = false
	}
	rec.CompletedAt = nil
	if rec.UserAShotAt != nil || rec.UserBShotAt != nil {
		rec.Status = StatusWaitingPartner
		rec.LifecycleState = LifecyclePartial
	} else {
		rec.Status = StatusReady
		rec.LifecycleState = LifecycleAvailable
	}
	rec.Revision++
	pref := h.svc.ensurePreferencesLocked(rec.PairingID)
	view := rec.viewForUser(userID, pref.RoleTurn)
	view.RoleTurn = pref.RoleTurn
	h.emitPartnerEvent(c.Request.Context(), userID, rec, push.EventPartnerShutterReset, "", now)
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
}

func (h *TogetherHandler) ResetTogetherPrompt(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	now := h.svc.now().UTC()
	if h.svc.db != nil {
		rec, pref, errStatus, errMsg, err := h.svc.resetTogetherPromptDB(c.Request.Context(), c.Param("id"), userID, now)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "reset_prompt_failed", "requestId": middleware.GetRequestID(c)})
			return
		}
		if errStatus != 0 {
			c.JSON(errStatus, gin.H{"code": 10000 + errStatus, "message": errMsg, "requestId": middleware.GetRequestID(c)})
			return
		}
		view := rec.viewForUser(userID, pref.RoleTurn)
		view.RoleTurn = pref.RoleTurn
		h.emitPartnerEvent(c.Request.Context(), userID, rec, push.EventPromptReset, "", now)
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
		return
	}
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	rec, ok := h.svc.sessions[c.Param("id")]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found", "requestId": middleware.GetRequestID(c)})
		return
	}
	if rec.UserAShotAt != nil || rec.UserBShotAt != nil {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "both_shutters_must_be_reset", "requestId": middleware.GetRequestID(c)})
		return
	}
	rec.SharedSeed++
	rec.SelectionLockedAt = nil
	rec.PromptLocked = false
	rec.CaptureFormatLocked = false
	rec.SelectedByUserID = nil
	rec.ConfirmedCaptureFormat = nil
	rec.UserAChoiceID = nil
	rec.UserBChoiceID = nil
	rec.UserAPrompt = nil
	rec.UserBPrompt = nil
	rec.Assignments = nil
	rec.Status = StatusReady
	rec.LifecycleState = LifecycleAvailable
	rec.Bundle = TogetherCandidateBundle{
		Shared: DrawCandidatesForFormat(rec.SharedSeed, "threeChoice", rec.CaptureFormat, 3),
	}
	rec.Revision++
	pref := h.svc.ensurePreferencesLocked(rec.PairingID)
	view := rec.viewForUser(userID, pref.RoleTurn)
	view.RoleTurn = pref.RoleTurn
	h.emitPartnerEvent(c.Request.Context(), userID, rec, push.EventPromptReset, "", now)
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
}

func (s *TogetherService) ensurePreferencesLocked(pairingID string) *TogetherPreferences {
	p := s.preferences[pairingID]
	if p == nil {
		p = &TogetherPreferences{
			InspirationMode: SelectionChooseOneOf3,
			CaptureFormat:   "single",
			RoleTurn:        "A",
			NextRoleTurn:    "A",
		}
		s.preferences[pairingID] = p
	}
	return p
}

func (h *TogetherHandler) GetPreferences(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	pairingID, _, _, ok := h.resolve(c.Request.Context(), userID)
	if !ok {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "no_active_pairing", "requestId": middleware.GetRequestID(c)})
		return
	}
	if h.svc.db != nil {
		dateKey := h.svc.now().UTC().Format("2006-01-02")
		pref, err := h.svc.loadOrInitPreferencesDB(c.Request.Context(), pairingID, dateKey)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "preferences_load_failed", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": pref, "requestId": middleware.GetRequestID(c)})
		return
	}
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	pref := h.svc.ensurePreferencesLocked(pairingID)
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": pref, "requestId": middleware.GetRequestID(c)})
}

type preferencesRequest struct {
	InspirationMode string `json:"inspirationMode"`
	CaptureFormat   string `json:"captureFormat,omitempty"`
}

func (h *TogetherHandler) UpdatePreferences(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	pairingID, _, _, ok := h.resolve(c.Request.Context(), userID)
	if !ok {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "no_active_pairing", "requestId": middleware.GetRequestID(c)})
		return
	}
	var req preferencesRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_request_body", "requestId": middleware.GetRequestID(c)})
		return
	}
	var inspPtr, fmtPtr *string
	if strings.TrimSpace(req.InspirationMode) != "" {
		switch req.InspirationMode {
		case SelectionChooseOneOf3, SelectionRandom, SelectionFree:
			m := req.InspirationMode
			inspPtr = &m
		default:
			c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_inspiration_mode", "requestId": middleware.GetRequestID(c)})
			return
		}
	}
	if strings.TrimSpace(req.CaptureFormat) != "" {
		switch req.CaptureFormat {
		case "single", "halfFrame", "doubleExposure":
			f := req.CaptureFormat
			fmtPtr = &f
		default:
			c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_capture_format", "requestId": middleware.GetRequestID(c)})
			return
		}
	}
	if h.svc.db != nil {
		now := h.svc.now().UTC()
		todayKey := now.Format("2006-01-02")
		tomorrowKey := now.AddDate(0, 0, 1).Format("2006-01-02")
		pref, err := h.svc.updatePreferencesDB(c.Request.Context(), pairingID, todayKey, tomorrowKey, inspPtr, fmtPtr)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "preferences_update_failed", "requestId": middleware.GetRequestID(c)})
			return
		}
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": pref, "requestId": middleware.GetRequestID(c)})
		return
	}
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	pref := h.svc.ensurePreferencesLocked(pairingID)
	if inspPtr != nil {
		pref.InspirationMode = *inspPtr
	}
	if fmtPtr != nil {
		pref.CaptureFormat = *fmtPtr
	}
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": pref, "requestId": middleware.GetRequestID(c)})
}

// GetOrCreateDayContext lazily prepares today's PairDayContext without locking or consuming shutters.
func (h *TogetherHandler) GetOrCreateDayContext(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	pairingID, userA, userB, ok := h.resolve(c.Request.Context(), userID)
	if !ok {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "no_active_pairing", "requestId": middleware.GetRequestID(c)})
		return
	}
	now := h.svc.now().UTC()
	tz := strings.TrimSpace(c.DefaultQuery("timezone", "UTC"))
	loc, err := time.LoadLocation(tz)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_timezone", "requestId": middleware.GetRequestID(c)})
		return
	}
	dateKey := strings.TrimSpace(c.Query("date"))
	if dateKey == "" {
		dateKey = now.In(loc).Format("2006-01-02")
	}
	if !isValidDateKey(dateKey) {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_date_format", "requestId": middleware.GetRequestID(c)})
		return
	}
	startsAt, expiresAt, _ := ComputeSessionWindow(dateKey, tz)

	if h.svc.db != nil {
		rec, pref, err := h.svc.getOrCreateDayContextDB(c.Request.Context(), pairingID, userA, userB, userID, dateKey, tz, startsAt, expiresAt)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "context_failed", "requestId": middleware.GetRequestID(c)})
			return
		}
		view := rec.viewForUser(userID, pref.RoleTurn)
		view.RoleTurn = pref.RoleTurn
		h.enrichViewProgress(c.Request.Context(), &view, userID, now)
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
		return
	}

	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	h.svc.pairingUsers[pairingID] = [2]string{userA, userB}
	pref := h.svc.ensurePreferencesLocked(pairingID)
	cadence := h.svc.ensureCadenceLocked(pairingID)

	for _, existing := range h.svc.sessions {
		if existing.PairingID == pairingID && existing.SessionDate == dateKey &&
			existing.Status != StatusCancelled && existing.Status != StatusExpired {
			view := existing.viewForUser(userID, cadence.DeciderTurn)
			view.RoleTurn = pref.RoleTurn
			c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
			return
		}
	}

	lockKey := pairingID + ":" + dateKey
	lock := h.svc.dailyLocks[lockKey]
	if lock == nil {
		seed, _ := resolveSeed(nil)
		bundle := TogetherCandidateBundle{}
		switch pref.InspirationMode {
		case SelectionRandom:
			bundle.Shared = DrawCandidates(seed, "random", 1)
		case SelectionFree:
			bundle.Shared = []PromptCandidate{{PromptID: "free", PromptTitle: "自由拍摄", EnglishTitle: "FREE", PromptType: "free", CatalogVersion: "1.0"}}
		default:
			bundle.Shared = DrawCandidates(seed, "threeChoice", 3)
		}
		lock = &dailyPromptLock{
			PairingID:     pairingID,
			SessionDate:   dateKey,
			SelectionMode: pref.InspirationMode,
			SharedSeed:    seed,
			Bundle:        bundle,
		}
		h.svc.dailyLocks[lockKey] = lock
	}

	id, _ := auth.NewUUIDv4()
	format := strings.TrimSpace(c.DefaultQuery("format", "halfFrame"))
	if format != "single" && format != "halfFrame" && format != "doubleExposure" {
		format = "halfFrame"
	}
	schedule := strings.TrimSpace(c.DefaultQuery("schedule", ScheduleSameDay))
	if format == "single" || (schedule != ScheduleSameDay && schedule != ScheduleAcrossDays) {
		schedule = ScheduleSameDay
	}

	rec := &togetherSessionRecord{
		SessionID:       id,
		PairingID:       pairingID,
		SessionDate:     dateKey,
		InitiatorUserID: userID,
		UserAID:         userA,
		UserBID:         userB,
		CaptureFormat:   format,
		CaptureSchedule: schedule,
		SelectionMode:   lock.SelectionMode,
		ScheduleKind:    ScheduleToday,
		Status:          StatusWaitingPartner,
		LifecycleState:  LifecycleAvailable,
		Revision:        1,
		StartsAt:        startsAt,
		ExpiresAt:       expiresAt,
		SharedSeed:      lock.SharedSeed,
		Bundle:          lock.Bundle,
	}
	if lock.SelectionMode == SelectionRandom || lock.SelectionMode == SelectionFree {
		if len(lock.Bundle.Shared) > 0 {
			p := lock.Bundle.Shared[0]
			rec.UserAPrompt = &p
			rec.UserBPrompt = &p
		}
	}
	h.svc.sessions[id] = rec
	view := rec.viewForUser(userID, cadence.DeciderTurn)
	view.RoleTurn = pref.RoleTurn
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
}

type confirmFirstWinsRequest struct {
	ChoiceID         string `json:"choiceId"`
	CaptureFormat    string `json:"captureFormat"`
	Format           string `json:"format"`
	ExpectedRevision *int64 `json:"expectedRevision"`
	IdempotencyKey   string `json:"idempotencyKey"`
}

// ConfirmSelectionFirstWins implements First-Confirm-Wins for chooseOneOfThree / random / free.
// If another partner already confirmed, returns the winning locked snapshot with alreadyConfirmed=true.
func (h *TogetherHandler) ConfirmSelectionFirstWins(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	var req confirmFirstWinsRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": "invalid_request_body", "requestId": middleware.GetRequestID(c)})
		return
	}
	now := h.svc.now().UTC()
	if h.svc.db != nil {
		reqFormat := strings.TrimSpace(req.CaptureFormat)
		if reqFormat == "" {
			reqFormat = strings.TrimSpace(req.Format)
		}
		rec, pref, alreadyConfirmed, errStatus, errMsg, err := h.svc.confirmFirstWinsDB(
			c.Request.Context(),
			c.Param("id"),
			userID,
			strings.TrimSpace(req.ChoiceID),
			reqFormat,
			now,
		)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"code": 10500, "message": "confirm_failed", "requestId": middleware.GetRequestID(c)})
			return
		}
		if errStatus != 0 {
			c.JSON(errStatus, gin.H{"code": 10000 + errStatus, "message": errMsg, "requestId": middleware.GetRequestID(c)})
			return
		}
		view := rec.viewForUser(userID, pref.RoleTurn)
		view.RoleTurn = pref.RoleTurn
		view.AlreadyConfirmed = alreadyConfirmed
		if !alreadyConfirmed {
			promptTitle := ""
			if view.MyResolvedPrompt != nil {
				promptTitle = view.MyResolvedPrompt.PromptTitle
			}
			h.emitPartnerEvent(c.Request.Context(), userID, rec, push.EventPromptSelected, promptTitle, now)
		}
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
		return
	}
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	rec, ok := h.svc.sessions[c.Param("id")]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found", "requestId": middleware.GetRequestID(c)})
		return
	}
	pref := h.svc.ensurePreferencesLocked(rec.PairingID)
	cadence := h.svc.ensureCadenceLocked(rec.PairingID)

	// If already locked (first-confirm-wins), return the winning snapshot without overwriting!
	if rec.CaptureFormatLocked || (rec.SelectionMode == SelectionChooseOneOf3 && rec.SelectionLockedAt != nil) {
		view := rec.viewForUser(userID, cadence.DeciderTurn)
		view.RoleTurn = pref.RoleTurn
		view.AlreadyConfirmed = rec.SelectedByUserID != nil && *rec.SelectedByUserID != userID
		c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
		return
	}

	if rec.Status == StatusExpired || rec.Status == StatusCancelled || !rec.ExpiresAt.After(now) {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "session_expired", "requestId": middleware.GetRequestID(c)})
		return
	}

	var chosen *PromptCandidate
	if rec.SelectionMode == SelectionRandom || rec.SelectionMode == SelectionFree {
		if len(rec.Bundle.Shared) > 0 {
			p := rec.Bundle.Shared[0]
			chosen = &p
		}
	} else {
		choiceID := strings.TrimSpace(req.ChoiceID)
		chosen = findCandidate(rec.Bundle.Shared, choiceID)
		if chosen == nil {
			c.JSON(http.StatusBadRequest, gin.H{"code": 10400, "message": ErrInvalidCandidateChoice.Error(), "requestId": middleware.GetRequestID(c)})
			return
		}
	}

	reqFormat := strings.TrimSpace(req.CaptureFormat)
	if reqFormat == "" {
		reqFormat = strings.TrimSpace(req.Format)
	}
	if reqFormat == "single" || reqFormat == "halfFrame" || reqFormat == "doubleExposure" {
		rec.CaptureFormat = reqFormat
	}
	rec.ConfirmedCaptureFormat = &rec.CaptureFormat
	rec.PromptLocked = true
	rec.CaptureFormatLocked = true
	rec.CaptureSchedule = ScheduleSameDay

	rec.SelectionLockedAt = &now
	rec.SelectedByUserID = &userID
	rec.Status = StatusReady
	rec.LifecycleState = LifecycleConfigured
	if chosen != nil {
		rec.UserAChoiceID = &chosen.PromptID
		rec.UserBChoiceID = &chosen.PromptID
		rec.UserAPrompt = chosen
		rec.UserBPrompt = chosen
		rec.Assignments = buildParticipantAssignments(rec.UserAID, rec.UserBID, pref.RoleTurn, rec.CaptureSchedule, *chosen)
	}
	rec.Revision++
	view := rec.viewForUser(userID, cadence.DeciderTurn)
	view.RoleTurn = pref.RoleTurn
	promptTitle := ""
	if chosen != nil {
		promptTitle = chosen.PromptTitle
	}
	h.emitPartnerEvent(c.Request.Context(), userID, rec, push.EventPromptSelected, promptTitle, now)
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": view, "requestId": middleware.GetRequestID(c)})
}

func buildParticipantAssignments(userA, userB, roleTurn, schedule string, prompt PromptCandidate) []ParticipantAssignment {
	firstUser, secondUser := userA, userB
	if roleTurn == "B" {
		firstUser, secondUser = userB, userA
	}
	p0, p1 := prompt.PromptTitle, prompt.PromptTitle
	if prompt.PromptType == "colorPair" && prompt.ColorHexA != "" && prompt.ColorHexB != "" {
		if prompt.ColorNameA != "" && prompt.ColorNameB != "" {
			p0, p1 = prompt.ColorNameA, prompt.ColorNameB
		} else if prompt.FirstPrompt != "" && prompt.SecondPrompt != "" {
			p0, p1 = prompt.FirstPrompt, prompt.SecondPrompt
		}
	} else if prompt.FirstPrompt != "" && prompt.SecondPrompt != "" {
		p0, p1 = prompt.FirstPrompt, prompt.SecondPrompt
	}
	day0, day1 := "today", "today"
	if schedule == ScheduleAcrossDays {
		day1 = "tomorrow"
	}
	return []ParticipantAssignment{
		{
			UserID:           firstUser,
			AssignmentIndex:  0,
			FrameIndex:       0,
			ExposureIndex:    0,
			AssignedPrompt:   p0,
			AssignedColorHex: prompt.ColorHexA,
			ScheduledDay:     day0,
		},
		{
			UserID:           secondUser,
			AssignmentIndex:  1,
			FrameIndex:       1,
			ExposureIndex:    1,
			AssignedPrompt:   p1,
			AssignedColorHex: prompt.ColorHexB,
			ScheduledDay:     day1,
		},
	}
}

func (s *TogetherService) ensureCadenceLocked(pairingID string) *CadenceState {
	st := s.cadences[pairingID]
	if st == nil {
		st = &CadenceState{
			CadenceMode: CadenceOccasional,
			DeciderTurn: "A",
		}
		s.cadences[pairingID] = st
	}
	return st
}

func (r *togetherSessionRecord) candidatesForUser(userID string) []PromptCandidate {
	switch r.SelectionMode {
	case SelectionPickForPartner:
		if userID == r.UserAID {
			return r.Bundle.UserA
		}
		return r.Bundle.UserB
	default:
		return r.Bundle.Shared
	}
}

func (r *togetherSessionRecord) lockSelectionLocked(now time.Time, deciderTurn string) {
	r.SelectionLockedAt = &now
	r.Status = StatusReady
	if r.SelectionMode == SelectionThreeChoice {
		aChoice := findCandidate(r.Bundle.Shared, *r.UserAChoiceID)
		bChoice := findCandidate(r.Bundle.Shared, *r.UserBChoiceID)
		if *r.UserAChoiceID == *r.UserBChoiceID || r.CaptureFormat == "halfFrame" {
			r.UserAPrompt = aChoice
			r.UserBPrompt = bChoice
		} else {
			// Strict Same Prompt conflict: use current deciderTurn ('A' or 'B')
			turn := deciderTurn
			r.ConflictResolvedBy = &turn
			if turn == "B" {
				r.UserAPrompt = bChoice
				r.UserBPrompt = bChoice
			} else {
				r.UserAPrompt = aChoice
				r.UserBPrompt = aChoice
			}
		}
	} else if r.SelectionMode == SelectionPickForPartner {
		// Swap: A receives what B chose for A (from B's candidate list), B receives what A chose for B.
		forA := findCandidate(r.Bundle.UserB, *r.UserBChoiceID)
		forB := findCandidate(r.Bundle.UserA, *r.UserAChoiceID)
		if forA != nil {
			p := *forA
			p.FromLabel = "From R."
			r.UserAPrompt = &p
		}
		if forB != nil {
			p := *forB
			p.FromLabel = "From L."
			r.UserBPrompt = &p
		}
	}
}

func findCandidate(list []PromptCandidate, id string) *PromptCandidate {
	for i := range list {
		if list[i].PromptID == id {
			c := list[i]
			return &c
		}
	}
	return nil
}

func (r *togetherSessionRecord) viewForUser(userID, deciderTurn string) TogetherSessionView {
	isA := userID == r.UserAID
	myChoice := r.UserBChoiceID
	partnerChosen := r.UserAChoiceID != nil
	partnerEligible := r.UserAEligible
	myResolved := r.UserBPrompt
	if isA {
		myChoice = r.UserAChoiceID
		partnerChosen = r.UserBChoiceID != nil
		partnerEligible = r.UserBEligible
		myResolved = r.UserAPrompt
	}
	summary := "waiting_confirmation"
	if r.UserAEligible != nil && r.UserBEligible != nil {
		if *r.UserAEligible && *r.UserBEligible {
			summary = "ready_today"
		} else {
			summary = "schedule_next_day"
		}
	}
	// Never expose resolved prompt or partner choice until selection is locked!
	var lockedAtStr, completedAtStr, userAShotStr, userBShotStr *string
	if r.SelectionLockedAt != nil {
		s := r.SelectionLockedAt.UTC().Format(time.RFC3339)
		lockedAtStr = &s
	} else {
		myResolved = nil
	}
	if r.CompletedAt != nil {
		s := r.CompletedAt.UTC().Format(time.RFC3339)
		completedAtStr = &s
	}
	if r.UserAShotAt != nil {
		s := r.UserAShotAt.UTC().Format(time.RFC3339)
		userAShotStr = &s
	}
	if r.UserBShotAt != nil {
		s := r.UserBShotAt.UTC().Format(time.RFC3339)
		userBShotStr = &s
	}
	_ = json.Marshal // keep encoding/json ready if needed for audit
	sched := r.CaptureSchedule
	if sched == "" {
		sched = ScheduleSameDay
	}
	life := r.LifecycleState
	if life == "" {
		life = LifecycleAvailable
	}
	myStatus := &TogetherParticipantServerStatus{
		ShutterConsumed: (isA && r.UserAShotAt != nil) || (!isA && r.UserBShotAt != nil),
		CaptureFailed:   (isA && r.UserACaptureFailed) || (!isA && r.UserBCaptureFailed),
	}
	partnerStatus := &TogetherParticipantServerStatus{
		ShutterConsumed: (isA && r.UserBShotAt != nil) || (!isA && r.UserAShotAt != nil),
		CaptureFailed:   (isA && r.UserBCaptureFailed) || (!isA && r.UserACaptureFailed),
	}
	return TogetherSessionView{
		SessionID:          r.SessionID,
		PairingID:          r.PairingID,
		SessionDate:        r.SessionDate,
		InitiatorUserID:    r.InitiatorUserID,
		UserAID:            r.UserAID,
		UserBID:            r.UserBID,
		CaptureFormat:          r.CaptureFormat,
		ConfirmedCaptureFormat: r.ConfirmedCaptureFormat,
		PromptLocked:           r.PromptLocked || r.SelectionLockedAt != nil,
		CaptureFormatLocked:    r.CaptureFormatLocked,
		SelectionLocked:        r.CaptureFormatLocked && (r.PromptLocked || r.SelectionLockedAt != nil),
		CaptureSchedule:        sched,
		SelectionMode:      r.SelectionMode,
		ScheduleKind:       r.ScheduleKind,
		Status:             r.Status,
		LifecycleState:     life,
		Revision:           r.Revision,
		StartsAt:           r.StartsAt.UTC().Format(time.RFC3339),
		ExpiresAt:          r.ExpiresAt.UTC().Format(time.RFC3339),
		SharedSeed:         r.SharedSeed,
		MyCandidates:       r.candidatesForUser(userID),
		MyChoiceID:         myChoice,
		SelectedByUserID:   r.SelectedByUserID,
		Assignments:        r.Assignments,
		PartnerHasChosen:   partnerChosen,
		PartnerEligible:    partnerEligible,
		EligibilitySummary: summary,
		SelectionLockedAt:  lockedAtStr,
		MyResolvedPrompt:   myResolved,
		ConflictResolvedBy: r.ConflictResolvedBy,
		DeciderTurn:        deciderTurn,
		UserAShotAt:        userAShotStr,
		UserBShotAt:        userBShotStr,
		CompletedAt:        completedAtStr,
		MyStatus:           myStatus,
		PartnerStatus:      partnerStatus,
		RevealStatus:       &TogetherRevealServerStatus{Ready: false},
	}
}
