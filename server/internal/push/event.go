package push

import (
	"fmt"
	"strings"
	"time"
)

const DefaultNotificationTitle = "灵光摄影"

const (
	EventPairingEstablished  = "pairing_established"
	EventPairingDissolved    = "pairing_dissolved"
	EventPromptSelected      = "prompt_selected"
	EventPromptReset         = "prompt_reset"
	EventPartnerCaptured     = "partner_captured"
	EventPartnerShutterReset = "partner_shutter_reset"
	EventArtworkReady        = "artwork_ready"
	EventHalfFrameReady      = "half_frame_ready"
	EventDoubleExposureReady = "double_exposure_ready"
	EventReplyReceived       = "reply_received"
)

type PartnerPushEvent struct {
	EventID    string            `json:"eventId"`
	EventType  string            `json:"eventType"`
	PairingID  string            `json:"pairingId,omitempty"`
	SessionID  string            `json:"sessionId,omitempty"`
	Revision   int64             `json:"revision"`
	DayKey     string            `json:"dayKey,omitempty"`
	OccurredAt string            `json:"occurredAt"`
	DeepLink   string            `json:"deepLink"`
	Title      string            `json:"title"`
	Body       string            `json:"body"`
	Extras     map[string]string `json:"extras,omitempty"`
}

func (e PartnerPushEvent) CollapseID() string {
	if e.SessionID != "" {
		switch e.EventType {
		case EventPromptSelected, EventPromptReset:
			return fmt.Sprintf("prompt:%s", e.SessionID)
		case EventPartnerCaptured, EventPartnerShutterReset:
			return fmt.Sprintf("shutter:%s", e.SessionID)
		case EventArtworkReady, EventHalfFrameReady, EventDoubleExposureReady:
			return fmt.Sprintf("artwork:%s", e.SessionID)
		}
	}
	return e.EventID
}

func (e PartnerPushEvent) ToDataMap() map[string]string {
	m := map[string]string{
		"eventId":    e.EventID,
		"eventType":  e.EventType,
		"occurredAt": e.OccurredAt,
		"deepLink":   e.DeepLink,
		"revision":   fmt.Sprintf("%d", e.Revision),
	}
	if e.PairingID != "" {
		m["pairingId"] = e.PairingID
	}
	if e.SessionID != "" {
		m["sessionId"] = e.SessionID
	}
	if e.DayKey != "" {
		m["dayKey"] = e.DayKey
	}
	for k, v := range e.Extras {
		if _, exists := m[k]; !exists && v != "" {
			m[k] = v
		}
	}
	return m
}

func NewPartnerEvent(eventType, pairingID, sessionID string, revision int64, dayKey, promptTitle, artworkID string, now time.Time) PartnerPushEvent {
	occurredAt := now.UTC().Format(time.RFC3339)
	eventID := buildDeterministicEventID(eventType, pairingID, sessionID, revision, artworkID, occurredAt)
	deepLink := buildDeepLink(eventType, pairingID, sessionID, dayKey, artworkID)
	body := buildNotificationBody(eventType, promptTitle)

	extras := map[string]string{}
	if artworkID != "" {
		extras["artworkId"] = artworkID
	}
	if promptTitle != "" && eventType == EventPromptSelected {
		extras["promptTitle"] = promptTitle
	}

	return PartnerPushEvent{
		EventID:    eventID,
		EventType:  eventType,
		PairingID:  pairingID,
		SessionID:  sessionID,
		Revision:   revision,
		DayKey:     dayKey,
		OccurredAt: occurredAt,
		DeepLink:   deepLink,
		Title:      DefaultNotificationTitle,
		Body:       body,
		Extras:     extras,
	}
}

func buildDeterministicEventID(eventType, pairingID, sessionID string, revision int64, artworkID, occurredAt string) string {
	switch eventType {
	case EventPairingEstablished, EventPairingDissolved:
		return fmt.Sprintf("%s:%s", eventType, pairingID)
	case EventArtworkReady, EventHalfFrameReady, EventDoubleExposureReady:
		if sessionID != "" {
			return fmt.Sprintf("%s:%s:%d", eventType, sessionID, revision)
		}
	case EventPromptSelected, EventPromptReset, EventPartnerCaptured, EventPartnerShutterReset:
		if sessionID != "" {
			return fmt.Sprintf("%s:%s:%d", eventType, sessionID, revision)
		}
	case EventReplyReceived:
		if artworkID != "" {
			return fmt.Sprintf("%s:%s:%s", eventType, artworkID, occurredAt)
		}
	}
	return fmt.Sprintf("%s:%s:%s:%d:%s", eventType, pairingID, sessionID, revision, occurredAt)
}

func buildDeepLink(eventType, pairingID, sessionID, dayKey, artworkID string) string {
	switch eventType {
	case EventPairingEstablished:
		return fmt.Sprintf("luminous://together/partner?pairingId=%s", pairingID)
	case EventPairingDissolved:
		return "luminous://together/partner"
	case EventPromptSelected:
		return fmt.Sprintf("luminous://together/prompt?sessionId=%s&dayKey=%s", sessionID, dayKey)
	case EventPromptReset:
		return fmt.Sprintf("luminous://together/prompt-select?sessionId=%s&dayKey=%s", sessionID, dayKey)
	case EventPartnerCaptured, EventPartnerShutterReset:
		return fmt.Sprintf("luminous://together/home?sessionId=%s&dayKey=%s", sessionID, dayKey)
	case EventArtworkReady, EventHalfFrameReady, EventDoubleExposureReady:
		return fmt.Sprintf("luminous://together/artwork?dayKey=%s&sessionId=%s&artworkId=%s", dayKey, sessionID, artworkID)
	case EventReplyReceived:
		return fmt.Sprintf("luminous://together/letter?artworkId=%s&dayKey=%s", artworkID, dayKey)
	default:
		return "luminous://together/home"
	}
}

func buildNotificationBody(eventType, promptTitle string) string {
	switch eventType {
	case EventPairingEstablished:
		return "你们开始共同记录时间了。"
	case EventPairingDissolved:
		return "共同摄影已结束。"
	case EventPromptSelected:
		title := strings.TrimSpace(promptTitle)
		if title == "" {
			return "对方选择了今天的灵感。"
		}
		return fmt.Sprintf("对方选择了「%s」。", title)
	case EventPromptReset:
		return "今天的灵感可以重新选择了。"
	case EventPartnerCaptured:
		return "对方完成了今天的拍摄。"
	case EventPartnerShutterReset:
		return "对方重新获得了今天的快门。"
	case EventArtworkReady:
		return "今天的两张照片，相遇了。"
	case EventHalfFrameReady:
		return "你们的半格照片已显影。"
	case EventDoubleExposureReady:
		return "两束光，终于重叠。"
	case EventReplyReceived:
		return "收到一封新的摄影回信。"
	default:
		return "你们的共同摄影有新动态。"
	}
}
