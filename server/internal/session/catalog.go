package session

import (
	_ "embed"
	"encoding/json"
	"hash/fnv"
	"strconv"
	"sync"
)

//go:embed embedded/prompts.json
var embeddedPromptsJSON []byte

//go:embed embedded/weights.json
var embeddedWeightsJSON []byte

//go:embed embedded/half_frame.json
var embeddedHalfFrameJSON []byte

//go:embed embedded/double_exposure.json
var embeddedDoubleExposureJSON []byte

type rawPromptVisual struct {
	Colors     []string `json:"colors"`
	ColorNames []string `json:"colorNames"`
	VisualSeed *int64   `json:"visualSeed"`
}

type rawSharedPrompt struct {
	ID             string          `json:"id"`
	Type           string          `json:"type"`
	Group          string          `json:"group"`
	Title          string          `json:"title"`
	EnglishTitle   string          `json:"englishTitle"`
	Hint           string          `json:"hint"`
	IsSpecial      bool            `json:"isSpecial"`
	ContentVersion int             `json:"contentVersion"`
	Visual         rawPromptVisual `json:"visual"`
}

type rawPairedPrompt struct {
	ID             string `json:"id"`
	Format         string `json:"format"`
	Title          string `json:"title"`
	EnglishTitle   string `json:"englishTitle"`
	FirstPrompt    string `json:"firstPrompt"`
	SecondPrompt   string `json:"secondPrompt"`
	VisualType     string `json:"visualType"`
	VisualSeed     int64  `json:"visualSeed"`
	ContentVersion int    `json:"contentVersion"`
}

type rawGroupWeight struct {
	Group  string `json:"group"`
	Weight int    `json:"weight"`
}

type rawWeightsConfig struct {
	Version        int              `json:"version"`
	SpecialPercent int              `json:"specialPercent"`
	GroupWeights   []rawGroupWeight `json:"groupWeights"`
}

type sharedCatalogData struct {
	allPrompts     []PromptCandidate
	normalByGroup  map[string][]PromptCandidate
	specialPrompts []PromptCandidate
	halfFrame      []PromptCandidate
	doubleExposure []PromptCandidate
	groupWeights   []rawGroupWeight
	specialPercent int
}

var (
	catalogOnce sync.Once
	catalogData *sharedCatalogData
)

func loadSharedCatalogData() *sharedCatalogData {
	catalogOnce.Do(func() {
		data := &sharedCatalogData{
			normalByGroup:  make(map[string][]PromptCandidate),
			specialPercent: 3,
		}

		var w rawWeightsConfig
		if err := json.Unmarshal(embeddedWeightsJSON, &w); err == nil {
			if w.SpecialPercent > 0 {
				data.specialPercent = w.SpecialPercent
			}
			data.groupWeights = w.GroupWeights
		}

		var rawPrompts []rawSharedPrompt
		if err := json.Unmarshal(embeddedPromptsJSON, &rawPrompts); err == nil {
			for _, rp := range rawPrompts {
				seed := int64(0)
				if rp.Visual.VisualSeed != nil {
					seed = *rp.Visual.VisualSeed
				} else {
					h := fnv.New64a()
					_, _ = h.Write([]byte(rp.ID))
					seed = int64(h.Sum64() & 0x7fffffff)
				}
				var colorA, colorB, nameA, nameB string
				if len(rp.Visual.Colors) > 0 {
					colorA = rp.Visual.Colors[0]
				}
				if len(rp.Visual.Colors) > 1 {
					colorB = rp.Visual.Colors[1]
				}
				if len(rp.Visual.ColorNames) > 0 {
					nameA = rp.Visual.ColorNames[0]
				}
				if len(rp.Visual.ColorNames) > 1 {
					nameB = rp.Visual.ColorNames[1]
				}
				ver := rp.ContentVersion
				if ver <= 0 {
					ver = 1
				}
				cand := PromptCandidate{
					PromptID:       rp.ID,
					PromptTitle:    rp.Title,
					EnglishTitle:   rp.EnglishTitle,
					PromptType:     rp.Type,
					Hint:           rp.Hint,
					VisualSeed:     seed,
					CatalogVersion: strconv.Itoa(ver),
					IsSpecial:      rp.IsSpecial,
					ColorHexA:      colorA,
					ColorHexB:      colorB,
					ColorNameA:     nameA,
					ColorNameB:     nameB,
				}
				data.allPrompts = append(data.allPrompts, cand)
				if rp.IsSpecial {
					data.specialPrompts = append(data.specialPrompts, cand)
				} else {
					grp := rp.Group
					if grp == "" {
						grp = "other"
					}
					data.normalByGroup[grp] = append(data.normalByGroup[grp], cand)
				}
			}
		}

		loadPaired := func(rawBytes []byte, fallbackType string) []PromptCandidate {
			var items []rawPairedPrompt
			if err := json.Unmarshal(rawBytes, &items); err != nil {
				return nil
			}
			out := make([]PromptCandidate, 0, len(items))
			for _, item := range items {
				ver := item.ContentVersion
				if ver <= 0 {
					ver = 1
				}
				ptype := item.VisualType
				if ptype == "" {
					ptype = fallbackType
				}
				out = append(out, PromptCandidate{
					PromptID:       item.ID,
					PromptTitle:    item.Title,
					EnglishTitle:   item.EnglishTitle,
					PromptType:     ptype,
					VisualSeed:     item.VisualSeed,
					CatalogVersion: strconv.Itoa(ver),
					FirstPrompt:    item.FirstPrompt,
					SecondPrompt:   item.SecondPrompt,
				})
			}
			return out
		}

		data.halfFrame = loadPaired(embeddedHalfFrameJSON, "halfFrame")
		data.doubleExposure = loadPaired(embeddedDoubleExposureJSON, "doubleExposure")
		catalogData = data
	})
	return catalogData
}

func selectWeightedCatalogCandidates(seed int64, count int, format string) []PromptCandidate {
	data := loadSharedCatalogData()
	if count <= 0 {
		return nil
	}

	// For halfFrame/doubleExposure, combine paired catalog + colorPair/full prompts;
	// for single, use the full weighted shared/inspiration/prompts.json catalog.
	var pool []PromptCandidate
	if format == "halfFrame" && len(data.halfFrame) > 0 {
		pool = append(pool, data.halfFrame...)
	} else if format == "doubleExposure" && len(data.doubleExposure) > 0 {
		pool = append(pool, data.doubleExposure...)
	}

	selected := make([]PromptCandidate, 0, count)
	used := make(map[string]bool, count)
	rng := seed
	if rng < 0 {
		rng = -rng
	}
	nextRand := func() int64 {
		rng = (rng*6364136223846793005 + 1442695040888963407) & 0x7fffffffffffffff
		return rng
	}

	for attempt := 0; len(selected) < count && attempt < count*24; attempt++ {
		var cand PromptCandidate
		if len(pool) > 0 && (nextRand()%100) < 70 {
			cand = pool[int(nextRand()%int64(len(pool)))]
		} else if len(data.specialPrompts) > 0 && int(nextRand()%100) < data.specialPercent {
			cand = data.specialPrompts[int(nextRand()%int64(len(data.specialPrompts)))]
		} else if len(data.groupWeights) > 0 {
			totalWeight := 0
			for _, gw := range data.groupWeights {
				if len(data.normalByGroup[gw.Group]) > 0 {
					totalWeight += gw.Weight
				}
			}
			if totalWeight > 0 {
				roll := int(nextRand() % int64(totalWeight))
				acc := 0
				chosenGroup := "poetry"
				for _, gw := range data.groupWeights {
					if len(data.normalByGroup[gw.Group]) == 0 {
						continue
					}
					acc += gw.Weight
					if roll < acc {
						chosenGroup = gw.Group
						break
					}
				}
				grpPool := data.normalByGroup[chosenGroup]
				cand = grpPool[int(nextRand()%int64(len(grpPool)))]
			}
		}
		if cand.PromptID == "" && len(data.allPrompts) > 0 {
			cand = data.allPrompts[int(nextRand()%int64(len(data.allPrompts)))]
		}
		if cand.PromptID != "" && !used[cand.PromptID] {
			used[cand.PromptID] = true
			selected = append(selected, cand)
		}
	}
	return selected
}
