package app

import (
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base32"
	"encoding/hex"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"
)

// Device is a phone that has been paired with this computer.
type Device struct {
	ID        string `json:"id"`
	Name      string `json:"name"`
	Platform  string `json:"platform"` // "android", "ios", "browser"
	TokenHash string `json:"tokenHash"`
	Paired    int64  `json:"paired"`
	LastSeen  int64  `json:"lastSeen"`
}

// Settings are saved in config.json in the app's config folder.
type Settings struct {
	BackupDir    string    `json:"backupDir"`
	PairSecret   string    `json:"pairSecret"`
	AllowBrowser bool      `json:"allowBrowser"`
	Language     string    `json:"language"` // a code from web/i18n/languages.json, or "" to follow the browser
	Devices      []*Device `json:"devices"`
	ComputerName string    `json:"computerName"`
}

// Config holds the settings and saves them safely.
type Config struct {
	mu   sync.Mutex
	dir  string
	s    Settings
	seen map[string]int64 // last-seen times not yet saved
}

// DefaultConfigDir is where settings, the certificate and the log live.
func DefaultConfigDir() string {
	if d, err := os.UserConfigDir(); err == nil {
		return filepath.Join(d, "KeepMyPhotos")
	}
	return filepath.Join(os.TempDir(), "KeepMyPhotos")
}

// DefaultBackupDir is Pictures/Phone Backup in the user's home folder.
func DefaultBackupDir() string {
	home, err := os.UserHomeDir()
	if err != nil {
		return "Phone Backup"
	}
	pics := filepath.Join(home, "Pictures")
	if _, err := os.Stat(pics); err != nil {
		pics = home
	}
	return filepath.Join(pics, "Phone Backup")
}

// LoadConfig reads config.json, creating it with safe defaults the first time.
func LoadConfig(dir string) (*Config, error) {
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return nil, err
	}
	c := &Config{dir: dir, seen: map[string]int64{}}
	b, err := os.ReadFile(filepath.Join(dir, "config.json"))
	switch {
	case err == nil:
		if err := json.Unmarshal(b, &c.s); err != nil {
			return nil, errors.New("config.json is damaged: " + err.Error())
		}
	case errors.Is(err, os.ErrNotExist):
		c.s.AllowBrowser = true
	default:
		return nil, err
	}
	if c.s.BackupDir == "" {
		c.s.BackupDir = DefaultBackupDir()
	}
	if c.s.PairSecret == "" {
		c.s.PairSecret = randomToken(16)
	}
	if c.s.ComputerName == "" {
		if h, err := os.Hostname(); err == nil {
			c.s.ComputerName = strings.TrimSuffix(h, ".local")
		} else {
			c.s.ComputerName = "My computer"
		}
	}
	return c, c.saveLocked()
}

// Dir is the config folder.
func (c *Config) Dir() string { return c.dir }

// Get returns a copy of the settings.
func (c *Config) Get() Settings {
	c.mu.Lock()
	defer c.mu.Unlock()
	s := c.s
	s.Devices = nil
	for _, d := range c.s.Devices {
		dd := *d
		if t, ok := c.seen[d.ID]; ok && t > dd.LastSeen {
			dd.LastSeen = t
		}
		s.Devices = append(s.Devices, &dd)
	}
	sort.Slice(s.Devices, func(i, j int) bool { return s.Devices[i].Paired < s.Devices[j].Paired })
	return s
}

// Update changes settings and saves them.
func (c *Config) Update(f func(s *Settings)) error {
	c.mu.Lock()
	defer c.mu.Unlock()
	f(&c.s)
	return c.saveLocked()
}

func (c *Config) saveLocked() error {
	for _, d := range c.s.Devices {
		if t, ok := c.seen[d.ID]; ok && t > d.LastSeen {
			d.LastSeen = t
		}
	}
	b, err := json.MarshalIndent(c.s, "", "  ")
	if err != nil {
		return err
	}
	tmp := filepath.Join(c.dir, "config.json.tmp")
	f, err := os.OpenFile(tmp, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o600)
	if err != nil {
		return err
	}
	if _, err := f.Write(b); err != nil {
		f.Close()
		return err
	}
	if err := f.Sync(); err != nil {
		f.Close()
		return err
	}
	f.Close()
	return os.Rename(tmp, filepath.Join(c.dir, "config.json"))
}

// Pair checks the secret from the QR code and adds a phone. It returns the phone's token.
func (c *Config) Pair(secret, name, platform string) (*Device, string, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if subtle.ConstantTimeCompare([]byte(secret), []byte(c.s.PairSecret)) != 1 {
		return nil, "", errors.New("this QR code is old; scan the one on the computer now")
	}
	name = strings.TrimSpace(name)
	if name == "" {
		name = "Phone"
	}
	if len([]rune(name)) > 40 {
		name = string([]rune(name)[:40])
	}
	switch platform {
	case "android", "ios", "browser":
	default:
		platform = "browser"
	}
	tok := randomToken(24)
	d := &Device{
		ID:        randomToken(8),
		Name:      uniqueDeviceName(c.s.Devices, name),
		Platform:  platform,
		TokenHash: hashToken(tok),
		Paired:    time.Now().UnixMilli(),
		LastSeen:  time.Now().UnixMilli(),
	}
	c.s.Devices = append(c.s.Devices, d)
	if err := c.saveLocked(); err != nil {
		return nil, "", err
	}
	dd := *d
	return &dd, tok, nil
}

func uniqueDeviceName(devs []*Device, name string) string {
	taken := map[string]bool{}
	for _, d := range devs {
		taken[strings.ToLower(d.Name)] = true
	}
	if !taken[strings.ToLower(name)] {
		return name
	}
	for i := 2; ; i++ {
		n := name + " " + itoa(i)
		if !taken[strings.ToLower(n)] {
			return n
		}
	}
}

func itoa(i int) string {
	if i == 0 {
		return "0"
	}
	var b []byte
	for i > 0 {
		b = append([]byte{byte('0' + i%10)}, b...)
		i /= 10
	}
	return string(b)
}

// DeviceForToken finds the phone that owns a token.
func (c *Config) DeviceForToken(tok string) *Device {
	if tok == "" {
		return nil
	}
	h := hashToken(tok)
	c.mu.Lock()
	defer c.mu.Unlock()
	for _, d := range c.s.Devices {
		if subtle.ConstantTimeCompare([]byte(h), []byte(d.TokenHash)) == 1 {
			c.seen[d.ID] = time.Now().UnixMilli()
			dd := *d
			return &dd
		}
	}
	return nil
}

// RemoveDevice forgets a phone. Its photos stay on the computer.
func (c *Config) RemoveDevice(id string) error {
	return c.Update(func(s *Settings) {
		out := s.Devices[:0]
		for _, d := range s.Devices {
			if d.ID != id {
				out = append(out, d)
			}
		}
		s.Devices = out
	})
}

// NewPairSecret makes the old QR code stop working.
func (c *Config) NewPairSecret() error {
	return c.Update(func(s *Settings) { s.PairSecret = randomToken(16) })
}

// SaveSeen writes last-seen times now and then.
func (c *Config) SaveSeen() error {
	c.mu.Lock()
	defer c.mu.Unlock()
	if len(c.seen) == 0 {
		return nil
	}
	err := c.saveLocked()
	c.seen = map[string]int64{}
	return err
}

var b32 = base32.StdEncoding.WithPadding(base32.NoPadding)

func randomToken(n int) string {
	b := make([]byte, n)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	return strings.ToLower(b32.EncodeToString(b))
}

func hashToken(t string) string {
	h := sha256.Sum256([]byte(t))
	return hex.EncodeToString(h[:])
}
