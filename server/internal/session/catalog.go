package session

import (
	_ "embed"
	"encoding/json"
	"hash/fnv"
	"strconv"
	"strings"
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
	allPrompts          []PromptCandidate
	normalByGroup       map[string][]PromptCandidate
	normalSingleByGroup map[string][]PromptCandidate
	colorPairPrompts    []PromptCandidate
	groupByID           map[string]string
	specialPrompts      []PromptCandidate
	halfFrame           []PromptCandidate
	doubleExposure      []PromptCandidate
	groupWeights        []rawGroupWeight
	specialPercent      int
}

var (
	catalogOnce sync.Once
	catalogData *sharedCatalogData
)

func loadSharedCatalogData() *sharedCatalogData {
	catalogOnce.Do(func() {
		data := &sharedCatalogData{
			normalByGroup:       make(map[string][]PromptCandidate),
			normalSingleByGroup: make(map[string][]PromptCandidate),
			groupByID:           make(map[string]string),
			specialPercent:      3,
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
				grp := rp.Group
				if grp == "" {
					grp = "other"
				}
				data.groupByID[rp.ID] = grp
				if rp.Type == "colorPair" {
					data.colorPairPrompts = append(data.colorPairPrompts, cand)
				}
				if rp.IsSpecial {
					data.specialPrompts = append(data.specialPrompts, cand)
				} else {
					data.normalByGroup[grp] = append(data.normalByGroup[grp], cand)
					if !isSplitSpecialCandidate(cand) {
						data.normalSingleByGroup[grp] = append(data.normalSingleByGroup[grp], cand)
					}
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

func isSplitSpecialCandidate(c PromptCandidate) bool {
	if c.PromptType == "colorPair" || c.PromptType == "halfFrame" || c.PromptType == "doubleExposure" {
		return true
	}
	return strings.TrimSpace(c.FirstPrompt) != "" && strings.TrimSpace(c.SecondPrompt) != ""
}

func isColorCandidate(c PromptCandidate) bool {
	return c.PromptType == "color" || c.PromptType == "colorPair"
}

func isWalkCandidate(c PromptCandidate) bool {
	return c.PromptType == "walk"
}

func candidateGroup(c PromptCandidate, data *sharedCatalogData) string {
	if g, ok := data.groupByID[c.PromptID]; ok && g != "" {
		return g
	}
	if c.PromptType != "" {
		return c.PromptType
	}
	return "other"
}

func drawNormalCandidate(data *sharedCatalogData, nextRand func() int64) PromptCandidate {
	if len(data.specialPrompts) > 0 && int(nextRand()%100) < data.specialPercent {
		cand := data.specialPrompts[int(nextRand()%int64(len(data.specialPrompts)))]
		if !isSplitSpecialCandidate(cand) {
			return cand
		}
	}
	if len(data.groupWeights) > 0 {
		totalWeight := 0
		for _, gw := range data.groupWeights {
			if len(data.normalSingleByGroup[gw.Group]) > 0 {
				totalWeight += gw.Weight
			}
		}
		if totalWeight > 0 {
			roll := int(nextRand() % int64(totalWeight))
			acc := 0
			chosenGroup := ""
			for _, gw := range data.groupWeights {
				if len(data.normalSingleByGroup[gw.Group]) == 0 {
					continue
				}
				acc += gw.Weight
				if roll < acc {
					chosenGroup = gw.Group
					break
				}
			}
			if chosenGroup != "" {
				grpPool := data.normalSingleByGroup[chosenGroup]
				return grpPool[int(nextRand()%int64(len(grpPool)))]
			}
		}
	}
	for _, c := range data.allPrompts {
		if !isSplitSpecialCandidate(c) {
			return c
		}
	}
	return PromptCandidate{}
}

func drawSpecialCandidate(data *sharedCatalogData, format string, nextRand func() int64) (PromptCandidate, bool) {
	var pool []PromptCandidate
	switch format {
	case "halfFrame":
		pool = append(pool, data.halfFrame...)
		pool = append(pool, data.colorPairPrompts...)
	case "doubleExposure":
		pool = append(pool, data.doubleExposure...)
		pool = append(pool, data.colorPairPrompts...)
	default:
		pool = append(pool, data.colorPairPrompts...)
	}
	if len(pool) == 0 {
		return PromptCandidate{}, false
	}
	return pool[int(nextRand()%int64(len(pool)))], true
}

func selectThreeChoiceCandidates(seed int64, count int, format string) []PromptCandidate {
	data := loadSharedCatalogData()
	if count <= 0 {
		return nil
	}

	rng := seed
	if rng < 0 {
		rng = -rng
	}
	nextRand := func() int64 {
		rng = (rng*6364136223846793005 + 1442695040888963407) & 0x7fffffffffffffff
		return rng
	}

	selected := make([]PromptCandidate, 0, count)
	used := make(map[string]bool, count)
	usedGroups := make(map[string]bool, count)
	hasColor := false
	hasWalk := false

	includeSpecial := (nextRand() % 100) < 60
	if includeSpecial {
		if sp, ok := drawSpecialCandidate(data, format, nextRand); ok && sp.PromptID != "" {
			used[sp.PromptID] = true
			if isColorCandidate(sp) {
				hasColor = true
			}
			if isWalkCandidate(sp) {
				hasWalk = true
			}
			selected = append(selected, sp)
		}
	}

	tryAddNormal := func(cand PromptCandidate, enforceGroupDiversity, enforceCategoryCaps bool) bool {
		if cand.PromptID == "" || used[cand.PromptID] || isSplitSpecialCandidate(cand) {
			return false
		}
		if enforceCategoryCaps {
			if hasColor && isColorCandidate(cand) {
				return false
			}
			if hasWalk && isWalkCandidate(cand) {
				return false
			}
		}
		grp := candidateGroup(cand, data)
		if enforceGroupDiversity && usedGroups[grp] {
			return false
		}
		used[cand.PromptID] = true
		usedGroups[grp] = true
		if isColorCandidate(cand) {
			hasColor = true
		}
		if isWalkCandidate(cand) {
			hasWalk = true
		}
		selected = append(selected, cand)
		return true
	}

	for attempt := 0; len(selected) < count && attempt < 64; attempt++ {
		tryAddNormal(drawNormalCandidate(data, nextRand), true, true)
	}
	for attempt := 0; len(selected) < count && attempt < 48; attempt++ {
		tryAddNormal(drawNormalCandidate(data, nextRand), false, true)
	}
	if len(selected) < count {
		for _, cand := range data.allPrompts {
			if len(selected) >= count {
				break
			}
			tryAddNormal(cand, false, false)
		}
	}

	for i := len(selected) - 1; i > 0; i-- {
		j := int(nextRand() % int64(i+1))
		selected[i], selected[j] = selected[j], selected[i]
	}
	return selected
}
