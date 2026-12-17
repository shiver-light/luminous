package auth

import (
	"encoding/json"
	"testing"
)

func TestValidateBirthday(t *testing.T) {
	if !ValidateBirthday(2, 29) {
		t.Fatalf("expected Feb 29 to be valid")
	}
	if !ValidateBirthday(7, 24) {
		t.Fatalf("expected Jul 24 to be valid")
	}
	if ValidateBirthday(2, 30) {
		t.Fatalf("expected Feb 30 to be invalid")
	}
	if ValidateBirthday(4, 31) {
		t.Fatalf("expected Apr 31 to be invalid")
	}
	if ValidateBirthday(0, 10) || ValidateBirthday(13, 1) {
		t.Fatalf("expected out-of-range month to be invalid")
	}
}

func TestSanitizeNickname(t *testing.T) {
	if SanitizeNickname("   ") != nil {
		t.Fatalf("expected blank nickname to be nil")
	}
	if SanitizeNickname("未有名姓") != nil || SanitizeNickname("Anonymous") != nil {
		t.Fatalf("expected placeholder nickname to be nil")
	}
	got := SanitizeNickname("  Ray  ")
	if got == nil || *got != "Ray" {
		t.Fatalf("expected trimmed Ray, got %v", got)
	}
}

func TestOptionalFieldJSON(t *testing.T) {
	var req patchProfileRequest
	if err := json.Unmarshal([]byte(`{"nickname":null,"birthdayMonth":7}`), &req); err != nil {
		t.Fatalf("unmarshal failed: %v", err)
	}
	if !req.Nickname.Set || !req.Nickname.Null {
		t.Fatalf("expected nickname to be explicitly null")
	}
	if !req.BirthdayMonth.Set || req.BirthdayMonth.Null || req.BirthdayMonth.Value != 7 {
		t.Fatalf("expected birthdayMonth=7")
	}
	if req.ShareBirthday.Set {
		t.Fatalf("expected shareBirthday to be unset")
	}
}
