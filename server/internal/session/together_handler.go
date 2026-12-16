package session

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/luminous-photo/luminous/server/internal/auth"
	"github.com/luminous-photo/luminous/server/internal/middleware"
)

type TogetherCandidateBundle struct {
	Shared []PromptCandidate `json:"shared,omitempty"`
	UserA  []PromptCandidate `json:"userA,omitempty"`
	UserB  []PromptCandidate `json:"userB,omitempty"`
}

type TogetherSessionView struct {
	SessionID          string            `json:"sessionId"`
	PairingID          string            `json:"pairingId"`
	SessionDate        string            `json:"sessionDate"`
	InitiatorUserID    string            `json:"initiatorUserId"`
	UserAID            string            `json:"userAId"`
	UserBID            string            `json:"userBId"`
	CaptureFormat      string            `json:"captureFormat"`
	SelectionMode      string            `json:"selectionMode"`
	ScheduleKind       string            `json:"scheduleKind"`
	Status             string            `json:"status"`
	Revision           int64             `json:"revision"`
	StartsAt           string            `json:"startsAt"`
	ExpiresAt          string            `json:"expiresAt"`
	SharedSeed         int64             `json:"sharedSeed"`
	MyCandidates       []PromptCandidate `json:"myCandidates,omitempty"`
	MyChoiceID         *string           `json:"myChoiceId"`
	PartnerHasChosen   bool              `json:"partnerHasChosen"`
	PartnerEligible    *bool             `json:"partnerEligible,omitempty"`
	EligibilitySummary string            `json:"eligibilitySummary"`
	SelectionLockedAt  *string           `json:"selectionLockedAt"`
	MyResolvedPrompt   *PromptCandidate  `json:"myResolvedPrompt"`
	ConflictResolvedBy *string           `json:"conflictResolvedBy"`
	DeciderTurn        string            `json:"deciderTurn"`
	UserAShotAt        *string           `json:"userAShotAt"`
	UserBShotAt        *string           `json:"userBShotAt"`
	CompletedAt        *string           `json:"completedAt"`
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
	cadences     map[string]*CadenceState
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
	CaptureFormat      string
	SelectionMode      string
	ScheduleKind       string
	Status             string
	Revision           int64
	StartsAt           time.Time
	ExpiresAt          time.Time
	SharedSeed         int64
	Bundle             TogetherCandidateBundle
	UserAEligible      *bool
	UserBEligible      *bool
	UserAChoiceID      *string
	UserBChoiceID      *string
	UserAPrompt        *PromptCandidate
	UserBPrompt        *PromptCandidate
	SelectionLockedAt  *time.Time
	ConflictResolvedBy *string
	UserAShotAt        *time.Time
	UserBShotAt        *time.Time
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
		dailyLocks:   make(map[string]*dailyPromptLock),
		sessions:     make(map[string]*togetherSessionRecord),
		pairingUsers: make(map[string][2]string),
		now:          now,
	}
}

type PairingResolver func(ctx context.Context, userID string) (pairingID string, userA string, userB string, ok bool)

type TogetherHandler struct {
	svc     *TogetherService
	resolve PairingResolver
}

func NewTogetherHandler(svc *TogetherService, resolve PairingResolver) *TogetherHandler {
	return &TogetherHandler{svc: svc, resolve: resolve}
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

func (h *TogetherHandler) ShootTogether(c *gin.Context) {
	userID := middleware.GetAuthUserID(c)
	now := h.svc.now().UTC()
	h.svc.mu.Lock()
	defer h.svc.mu.Unlock()
	rec, ok := h.svc.sessions[c.Param("id")]
	if !ok || (rec.UserAID != userID && rec.UserBID != userID) {
		c.JSON(http.StatusNotFound, gin.H{"code": 10404, "message": "session_not_found", "requestId": middleware.GetRequestID(c)})
		return
	}
	if rec.Status == StatusExpired || rec.Status == StatusCancelled || !IsInSessionWindow(now, rec.StartsAt, rec.ExpiresAt) {
		c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": "session_expired", "requestId": middleware.GetRequestID(c)})
		return
	}
	if userID == rec.UserAID {
		if rec.UserAShotAt != nil {
			c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": ErrAlreadyShot.Error(), "requestId": middleware.GetRequestID(c)})
			return
		}
		rec.UserAShotAt = &now
	} else {
		if rec.UserBShotAt != nil {
			c.JSON(http.StatusConflict, gin.H{"code": 10409, "message": ErrAlreadyShot.Error(), "requestId": middleware.GetRequestID(c)})
			return
		}
		rec.UserBShotAt = &now
	}
	cadence := h.svc.ensureCadenceLocked(rec.PairingID)
	if rec.UserAShotAt != nil && rec.UserBShotAt != nil {
		rec.Status = StatusCompleted
		rec.CompletedAt = &now
		if rec.ConflictResolvedBy != nil {
			if cadence.DeciderTurn == "A" {
				cadence.DeciderTurn = "B"
			} else {
				cadence.DeciderTurn = "A"
			}
		}
	} else {
		rec.Status = StatusInProgress
	}
	rec.Revision++
	c.JSON(http.StatusOK, gin.H{"code": 0, "data": rec.viewForUser(userID, cadence.DeciderTurn), "requestId": middleware.GetRequestID(c)})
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
	return TogetherSessionView{
		SessionID:          r.SessionID,
		PairingID:          r.PairingID,
		SessionDate:        r.SessionDate,
		InitiatorUserID:    r.InitiatorUserID,
		UserAID:            r.UserAID,
		UserBID:            r.UserBID,
		CaptureFormat:      r.CaptureFormat,
		SelectionMode:      r.SelectionMode,
		ScheduleKind:       r.ScheduleKind,
		Status:             r.Status,
		Revision:           r.Revision,
		StartsAt:           r.StartsAt.UTC().Format(time.RFC3339),
		ExpiresAt:          r.ExpiresAt.UTC().Format(time.RFC3339),
		SharedSeed:         r.SharedSeed,
		MyCandidates:       r.candidatesForUser(userID),
		MyChoiceID:         myChoice,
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
	}
}
