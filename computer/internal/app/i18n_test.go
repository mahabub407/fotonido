package app

import (
	"encoding/json"
	"io/fs"
	"regexp"
	"sort"
	"strings"
	"testing"
)

var placeholder = regexp.MustCompile(`\{[a-z]+\}`)

func loadLang(t *testing.T, code string) map[string]string {
	t.Helper()
	b, err := fs.ReadFile(webFS, "web/i18n/"+code+".json")
	if err != nil {
		t.Fatalf("%s: %v", code, err)
	}
	var m map[string]string
	if err := json.Unmarshal(b, &m); err != nil {
		t.Fatalf("%s: %v", code, err)
	}
	return m
}

func phs(s string) string {
	p := placeholder.FindAllString(s, -1)
	sort.Strings(p)
	return strings.Join(p, ",")
}

// Every language has every sentence, with the same {placeholders} as English.
func TestTranslationsComplete(t *testing.T) {
	en := loadLang(t, "en")
	langs := Languages()
	if len(langs) < 30 {
		t.Fatalf("only %d languages", len(langs))
	}
	for code := range langs {
		if code == "en" {
			continue
		}
		m := loadLang(t, code)
		for k, v := range en {
			tr, ok := m[k]
			if !ok || strings.TrimSpace(tr) == "" {
				t.Errorf("%s: missing %q", code, k)
				continue
			}
			if phs(tr) != phs(v) {
				t.Errorf("%s: %q has %s, English has %s", code, k, phs(tr), phs(v))
			}
		}
		for k := range m {
			if _, ok := en[k]; !ok {
				t.Errorf("%s: extra key %q", code, k)
			}
		}
	}
}
