package session

import (
	"testing"
)

func TestThreeChoiceGenerationDistributionAndConstraints(t *testing.T) {
	const iterations = 10000
	formats := []string{"single", "halfFrame", "doubleExposure"}

	for _, format := range formats {
		specialCountTotal := 0
		posCounts := [3]int{}

		for i := 0; i < iterations; i++ {
			seed := int64(100000 + i*7919)
			cands := DrawCandidatesForFormat(seed, "threeChoice", format, 3)
			if len(cands) != 3 {
				t.Fatalf("format=%s iter=%d expected 3 candidates, got %d", format, i, len(cands))
			}

			seenIDs := make(map[string]bool, 3)
			specialInBatch := 0
			colorInBatch := 0
			walkInBatch := 0
			specialIdx := -1

			for idx, c := range cands {
				if c.PromptID == "" {
					t.Fatalf("format=%s iter=%d idx=%d empty prompt ID", format, i, idx)
				}
				if seenIDs[c.PromptID] {
					t.Fatalf("format=%s iter=%d duplicate prompt ID %s", format, i, c.PromptID)
				}
				seenIDs[c.PromptID] = true

				if isSplitSpecialCandidate(c) {
					specialInBatch++
					specialIdx = idx
				}
				if isColorCandidate(c) {
					colorInBatch++
				}
				if isWalkCandidate(c) {
					walkInBatch++
				}
			}

			if specialInBatch > 1 {
				t.Fatalf("format=%s iter=%d specialInBatch=%d exceeds 1", format, i, specialInBatch)
			}
			if colorInBatch > 1 {
				t.Fatalf("format=%s iter=%d colorInBatch=%d exceeds 1", format, i, colorInBatch)
			}
			if walkInBatch > 1 {
				t.Fatalf("format=%s iter=%d walkInBatch=%d exceeds 1", format, i, walkInBatch)
			}

			if specialInBatch == 1 {
				specialCountTotal++
				posCounts[specialIdx]++
			}
		}

		specialRate := float64(specialCountTotal) / float64(iterations)
		if specialRate < 0.57 || specialRate > 0.63 {
			t.Fatalf("format=%s specialRate=%.4f outside expected [0.57, 0.63]", format, specialRate)
		}

		for pos, cnt := range posCounts {
			posRate := float64(cnt) / float64(specialCountTotal)
			if posRate < 0.28 || posRate > 0.39 {
				t.Fatalf("format=%s pos=%d rate=%.4f outside expected [0.28, 0.39]", format, pos, posRate)
			}
		}

		t.Logf("format=%s iterations=%d specialRate=%.4f posRates=[%.3f, %.3f, %.3f]",
			format,
			iterations,
			specialRate,
			float64(posCounts[0])/float64(specialCountTotal),
			float64(posCounts[1])/float64(specialCountTotal),
			float64(posCounts[2])/float64(specialCountTotal),
		)
	}
}

func TestThreeChoiceConsistencyAndReset(t *testing.T) {
	seed := int64(424242)
	first := DrawCandidatesForFormat(seed, "threeChoice", "halfFrame", 3)
	second := DrawCandidatesForFormat(seed, "threeChoice", "halfFrame", 3)

	if len(first) != 3 || len(second) != 3 {
		t.Fatalf("expected 3 candidates, got %d and %d", len(first), len(second))
	}
	for i := 0; i < 3; i++ {
		if first[i].PromptID != second[i].PromptID {
			t.Fatalf("determinism mismatch at %d: %s vs %s", i, first[i].PromptID, second[i].PromptID)
		}
	}

	// Simulate Time Exception reset (seed + 1)
	reset := DrawCandidatesForFormat(seed+1, "threeChoice", "halfFrame", 3)
	if len(reset) != 3 {
		t.Fatalf("reset expected 3 candidates, got %d", len(reset))
	}
	specialCount := 0
	colorCount := 0
	walkCount := 0
	seen := map[string]bool{}
	for _, c := range reset {
		if seen[c.PromptID] {
			t.Fatalf("duplicate ID after reset: %s", c.PromptID)
		}
		seen[c.PromptID] = true
		if isSplitSpecialCandidate(c) {
			specialCount++
		}
		if isColorCandidate(c) {
			colorCount++
		}
		if isWalkCandidate(c) {
			walkCount++
		}
	}
	if specialCount > 1 || colorCount > 1 || walkCount > 1 {
		t.Fatalf("reset violated caps: special=%d color=%d walk=%d", specialCount, colorCount, walkCount)
	}
}

func TestIsSplitSpecialCandidateDoesNotUseTitleText(t *testing.T) {
	c := PromptCandidate{
		PromptID:    "contrast-001",
		PromptTitle: "光与影和风&雨",
		PromptType:  "contrast",
	}
	if isSplitSpecialCandidate(c) {
		t.Fatalf("normal contrast prompt should not be classified as split-special by title characters")
	}
}
