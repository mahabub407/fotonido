package app

import (
	"bufio"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"sync/atomic"
	"time"
	"unicode"
)

// Entry is one backed-up file, as written to the index.
type Entry struct {
	SHA256   string `json:"sha256"`
	Path     string `json:"path"` // relative to the backup folder, with forward slashes
	Size     int64  `json:"size"`
	Device   string `json:"device"`
	LocalID  string `json:"localId,omitempty"`
	Name     string `json:"name"`
	Taken    int64  `json:"taken,omitempty"`    // Unix milliseconds
	Modified int64  `json:"modified,omitempty"` // Unix milliseconds
	Added    int64  `json:"added"`              // Unix milliseconds
}

// FileMeta is what a phone tells us about a file before sending it.
type FileMeta struct {
	LocalID  string `json:"id"`
	Name     string `json:"name"`
	Size     int64  `json:"size"`
	SHA256   string `json:"sha256,omitempty"`
	Taken    int64  `json:"taken,omitempty"`
	Modified int64  `json:"modified,omitempty"`
}

// Errors the API turns into friendly messages for the phone.
var (
	ErrDiskFull     = errors.New("the computer is nearly full")
	ErrBadOffset    = errors.New("upload offset does not match")
	ErrTooMuchData  = errors.New("more data than the file size")
	ErrHashMismatch = errors.New("the file arrived damaged and will be sent again")
	ErrNoUpload     = errors.New("unknown upload")
	ErrBadMeta      = errors.New("bad file details")
)

// reserveBytes is the space we always leave free on the computer's disk.
const reserveBytes = 512 << 20

// Store keeps the backed-up files and an append-only index of them.
type Store struct {
	mu      sync.Mutex
	root    string
	meta    string
	byHash  map[string]*Entry
	bySig   map[string]string // device + local id + size + modified -> sha256
	idx     *os.File
	uploads map[string]*upload
	stats   storeStats

	// freeSpace is replaceable in tests.
	freeSpace func(path string) (uint64, error)
	now       func() time.Time
}

type storeStats struct {
	Files int   `json:"files"`
	Bytes int64 `json:"bytes"`
}

type upload struct {
	mu       sync.Mutex
	ID       string   `json:"id"`
	Device   string   `json:"device"`
	DevName  string   `json:"deviceName"`
	Meta     FileMeta `json:"meta"`
	Started  int64    `json:"started"`
	partPath string
	offset   atomic.Int64
}

// OpenStore opens (or creates) a backup folder.
func OpenStore(root string) (*Store, error) {
	abs, err := filepath.Abs(root)
	if err != nil {
		return nil, err
	}
	s := &Store{
		root:      abs,
		meta:      filepath.Join(abs, ".keepmyphotos"),
		byHash:    map[string]*Entry{},
		bySig:     map[string]string{},
		uploads:   map[string]*upload{},
		freeSpace: diskFree,
		now:       time.Now,
	}
	if err := os.MkdirAll(filepath.Join(s.meta, "partial"), 0o755); err != nil {
		return nil, err
	}
	if err := s.loadIndex(); err != nil {
		return nil, err
	}
	s.loadPartials()
	return s, nil
}

// Root is the backup folder.
func (s *Store) Root() string { return s.root }

// Close closes the index file.
func (s *Store) Close() error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.idx != nil {
		err := s.idx.Close()
		s.idx = nil
		return err
	}
	return nil
}

func sigKey(device string, m FileMeta) string {
	return fmt.Sprintf("%s\x00%s\x00%d\x00%d", device, m.LocalID, m.Size, m.Modified)
}

func (s *Store) loadIndex() error {
	path := filepath.Join(s.meta, "index.jsonl")
	f, err := os.OpenFile(path, os.O_RDWR|os.O_CREATE, 0o644)
	if err != nil {
		return err
	}
	sc := bufio.NewScanner(f)
	sc.Buffer(make([]byte, 64*1024), 4<<20)
	var good int64
	for sc.Scan() {
		line := sc.Bytes()
		var e Entry
		if len(line) == 0 || json.Unmarshal(line, &e) != nil || e.SHA256 == "" {
			// A half-written last line after a power cut; everything before it is kept.
			continue
		}
		good += int64(len(line)) + 1
		s.addLocked(&e)
	}
	if err := sc.Err(); err != nil {
		f.Close()
		return err
	}
	// Make sure the next record starts on its own line.
	if st, err := f.Stat(); err == nil && st.Size() > 0 {
		buf := make([]byte, 1)
		if _, err := f.ReadAt(buf, st.Size()-1); err == nil && buf[0] != '\n' {
			if _, err := f.WriteAt([]byte("\n"), st.Size()); err != nil {
				f.Close()
				return err
			}
		}
	}
	if _, err := f.Seek(0, io.SeekEnd); err != nil {
		f.Close()
		return err
	}
	s.idx = f
	return nil
}

func (s *Store) addLocked(e *Entry) {
	if _, ok := s.byHash[e.SHA256]; !ok {
		s.byHash[e.SHA256] = e
		s.stats.Files++
		s.stats.Bytes += e.Size
	}
	if e.LocalID != "" {
		s.bySig[sigKey(e.Device, FileMeta{LocalID: e.LocalID, Size: e.Size, Modified: e.Modified})] = e.SHA256
	}
}

func (s *Store) appendLocked(e *Entry) error {
	b, err := json.Marshal(e)
	if err != nil {
		return err
	}
	b = append(b, '\n')
	if _, err := s.idx.Write(b); err != nil {
		return err
	}
	if err := s.idx.Sync(); err != nil {
		return err
	}
	s.addLocked(e)
	return nil
}

func (s *Store) loadPartials() {
	dir := filepath.Join(s.meta, "partial")
	items, _ := os.ReadDir(dir)
	cutoff := time.Now().Add(-14 * 24 * time.Hour)
	for _, it := range items {
		if !strings.HasSuffix(it.Name(), ".json") {
			continue
		}
		jp := filepath.Join(dir, it.Name())
		b, err := os.ReadFile(jp)
		u := upload{}
		if err != nil || json.Unmarshal(b, &u) != nil || u.ID == "" {
			os.Remove(jp)
			continue
		}
		u.partPath = filepath.Join(dir, u.ID+".part")
		st, err := os.Stat(u.partPath)
		if err != nil || st.ModTime().Before(cutoff) {
			os.Remove(jp)
			os.Remove(u.partPath)
			continue
		}
		u.offset.Store(st.Size())
		s.uploads[u.ID] = &u
	}
}

// Have reports which of the phone's files are already safe on this computer, with the
// SHA-256 of each, keyed by the phone's own id for the file.
func (s *Store) Have(device string, items []FileMeta) map[string]string {
	s.mu.Lock()
	defer s.mu.Unlock()
	have := map[string]string{}
	for _, m := range items {
		if m.SHA256 != "" {
			h := strings.ToLower(m.SHA256)
			if _, ok := s.byHash[h]; ok {
				have[m.LocalID] = h
				continue
			}
		}
		if h, ok := s.bySig[sigKey(device, m)]; ok {
			have[m.LocalID] = h
		}
	}
	return have
}

// BeginResult tells the phone where to continue.
type BeginResult struct {
	UploadID string `json:"uploadId,omitempty"`
	Offset   int64  `json:"offset"`
	Done     bool   `json:"done"`
	Path     string `json:"path,omitempty"`
	SHA256   string `json:"sha256,omitempty"`
}

var hexRe = regexp.MustCompile(`^[0-9a-f]{64}$`)

// Begin starts or resumes an upload.
func (s *Store) Begin(device, deviceName string, m FileMeta) (BeginResult, error) {
	m.SHA256 = strings.ToLower(strings.TrimSpace(m.SHA256))
	if m.Size < 0 || m.LocalID == "" || len(m.LocalID) > 1024 || len(m.Name) > 1024 ||
		(m.SHA256 != "" && !hexRe.MatchString(m.SHA256)) {
		return BeginResult{}, ErrBadMeta
	}
	s.mu.Lock()
	defer s.mu.Unlock()

	// Already here? Record that this phone has it too, and skip sending it.
	if m.SHA256 != "" {
		if e, ok := s.byHash[m.SHA256]; ok {
			if err := s.aliasLocked(e, device, m); err != nil {
				return BeginResult{}, err
			}
			return BeginResult{Done: true, Path: e.Path, SHA256: e.SHA256}, nil
		}
	}
	if h, ok := s.bySig[sigKey(device, m)]; ok {
		e := s.byHash[h]
		return BeginResult{Done: true, Path: e.Path, SHA256: h}, nil
	}

	id := uploadID(device, m)
	u, ok := s.uploads[id]
	if !ok {
		u = &upload{ID: id, Device: device, DevName: deviceName, Meta: m, Started: s.now().UnixMilli()}
		u.partPath = filepath.Join(s.meta, "partial", id+".part")
		if err := s.checkSpace(m.Size); err != nil {
			return BeginResult{}, err
		}
		f, err := os.OpenFile(u.partPath, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0o644)
		if err != nil {
			return BeginResult{}, err
		}
		f.Close()
		b, _ := json.Marshal(u)
		if err := os.WriteFile(filepath.Join(s.meta, "partial", id+".json"), b, 0o644); err != nil {
			return BeginResult{}, err
		}
		s.uploads[id] = u
	} else {
		u.DevName = deviceName
		if err := s.checkSpace(m.Size - u.offset.Load()); err != nil {
			return BeginResult{}, err
		}
	}
	if m.Size == 0 {
		// Nothing to send: finish straight away.
		s.mu.Unlock()
		r, err := s.finish(u)
		s.mu.Lock()
		return r, err
	}
	return BeginResult{UploadID: id, Offset: u.offset.Load()}, nil
}

func uploadID(device string, m FileMeta) string {
	h := sha256.Sum256([]byte(sigKey(device, m) + "\x00" + m.Name + "\x00" + m.SHA256))
	return hex.EncodeToString(h[:16])
}

func (s *Store) checkSpace(need int64) error {
	free, err := s.freeSpace(s.root)
	if err != nil {
		return nil // can't tell; let the write itself fail if it must
	}
	if need < 0 {
		need = 0
	}
	if free < uint64(need)+reserveBytes {
		return ErrDiskFull
	}
	return nil
}

func (s *Store) aliasLocked(e *Entry, device string, m FileMeta) error {
	if m.LocalID == "" {
		return nil
	}
	if _, ok := s.bySig[sigKey(device, m)]; ok {
		return nil
	}
	alias := *e
	alias.Device = device
	alias.LocalID = m.LocalID
	alias.Modified = m.Modified
	alias.Name = m.Name
	alias.Added = s.now().UnixMilli()
	if m.Size != e.Size {
		return nil
	}
	return s.appendLocked(&alias)
}

// Write adds bytes to an upload at the given offset. It returns the new offset.
func (s *Store) Write(id string, offset int64, body io.Reader) (int64, *BeginResult, error) {
	s.mu.Lock()
	u, ok := s.uploads[id]
	s.mu.Unlock()
	if !ok {
		return 0, nil, ErrNoUpload
	}
	u.mu.Lock()
	if offset != u.offset.Load() {
		cur := u.offset.Load()
		u.mu.Unlock()
		return cur, nil, ErrBadOffset
	}
	f, err := os.OpenFile(u.partPath, os.O_WRONLY, 0o644)
	if err != nil {
		u.mu.Unlock()
		return offset, nil, err
	}
	if _, err := f.Seek(offset, io.SeekStart); err != nil {
		f.Close()
		u.mu.Unlock()
		return offset, nil, err
	}
	remaining := u.Meta.Size - offset
	n, copyErr := io.Copy(f, io.LimitReader(body, remaining))
	cur := u.offset.Add(n)
	var extra [1]byte
	tooMuch := false
	if copyErr == nil && cur == u.Meta.Size {
		if k, _ := body.Read(extra[:]); k > 0 {
			tooMuch = true
		}
	}
	closeErr := f.Close()
	u.mu.Unlock()
	if tooMuch {
		s.discard(u)
		return 0, nil, ErrTooMuchData
	}
	if copyErr != nil {
		return cur, nil, copyErr
	}
	if closeErr != nil {
		return cur, nil, closeErr
	}
	if cur == u.Meta.Size {
		r, err := s.finish(u)
		if err != nil {
			return 0, nil, err
		}
		return cur, &r, nil
	}
	return cur, nil, nil
}

func (s *Store) discard(u *upload) {
	s.mu.Lock()
	delete(s.uploads, u.ID)
	s.mu.Unlock()
	os.Remove(u.partPath)
	os.Remove(filepath.Join(s.meta, "partial", u.ID+".json"))
}

// finish checks the file, moves it into place and records it.
func (s *Store) finish(u *upload) (BeginResult, error) {
	u.mu.Lock()
	defer u.mu.Unlock()
	f, err := os.OpenFile(u.partPath, os.O_RDWR, 0o644)
	if err != nil {
		return BeginResult{}, err
	}
	h := sha256.New()
	n, err := io.Copy(h, f)
	if err == nil {
		err = f.Sync() // make sure it is really on the disk
	}
	f.Close()
	if err != nil {
		return BeginResult{}, err
	}
	sum := hex.EncodeToString(h.Sum(nil))
	if n != u.Meta.Size || (u.Meta.SHA256 != "" && sum != u.Meta.SHA256) {
		s.discard(u)
		return BeginResult{}, ErrHashMismatch
	}

	s.mu.Lock()
	defer s.mu.Unlock()
	if e, ok := s.byHash[sum]; ok {
		// Same photo already saved (for example from another phone).
		err := s.aliasLocked(e, u.Device, u.Meta)
		s.removeUploadLocked(u)
		return BeginResult{Done: true, Path: e.Path, SHA256: sum}, err
	}

	when := u.Meta.Taken
	if when <= 0 {
		when = u.Meta.Modified
	}
	if when <= 0 {
		when = s.now().UnixMilli()
	}
	t := time.UnixMilli(when)
	relDir := filepath.Join(safeName(u.DevName, "Phone"), t.Format("2006"), t.Format("2006-01"))
	dir := filepath.Join(s.root, relDir)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		return BeginResult{}, err
	}
	name := safeName(lastPart(u.Meta.Name), "photo")
	dest, err := uniquePath(dir, name)
	if err != nil {
		return BeginResult{}, err
	}
	if err := os.Rename(u.partPath, dest); err != nil {
		return BeginResult{}, err
	}
	_ = os.Chtimes(dest, t, t)
	syncDir(dir)
	rel, _ := filepath.Rel(s.root, dest)
	e := &Entry{
		SHA256: sum, Path: filepath.ToSlash(rel), Size: n, Device: u.Device,
		LocalID: u.Meta.LocalID, Name: u.Meta.Name, Taken: u.Meta.Taken,
		Modified: u.Meta.Modified, Added: s.now().UnixMilli(),
	}
	if err := s.appendLocked(e); err != nil {
		return BeginResult{}, err
	}
	s.removeUploadLocked(u)
	return BeginResult{Done: true, Path: e.Path, SHA256: sum}, nil
}

func (s *Store) removeUploadLocked(u *upload) {
	delete(s.uploads, u.ID)
	os.Remove(u.partPath)
	os.Remove(filepath.Join(s.meta, "partial", u.ID+".json"))
}

// Verify re-reads each file from disk right now and returns the hashes that match.
// The phone only deletes photos that come back from here.
func (s *Store) Verify(hashes []string) []string {
	var ok []string
	for _, h := range hashes {
		h = strings.ToLower(h)
		s.mu.Lock()
		e, found := s.byHash[h]
		var path string
		if found {
			path = filepath.Join(s.root, filepath.FromSlash(e.Path))
		}
		s.mu.Unlock()
		if !found {
			continue
		}
		if sum, err := hashFile(path); err == nil && sum == h {
			ok = append(ok, h)
		}
	}
	return ok
}

// Stats returns how much is stored.
func (s *Store) Stats() (files int, bytes int64) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.stats.Files, s.stats.Bytes
}

// DeviceCounts returns how many files each phone has backed up.
func (s *Store) DeviceCounts() map[string]int {
	s.mu.Lock()
	defer s.mu.Unlock()
	seen := map[string]map[string]bool{}
	for k, h := range s.bySig {
		dev := strings.SplitN(k, "\x00", 2)[0]
		if seen[dev] == nil {
			seen[dev] = map[string]bool{}
		}
		seen[dev][h] = true
	}
	out := map[string]int{}
	for d, m := range seen {
		out[d] = len(m)
	}
	return out
}

// ActiveUploads lists uploads in progress (for the status page).
func (s *Store) ActiveUploads() []UploadInfo {
	s.mu.Lock()
	defer s.mu.Unlock()
	var out []UploadInfo
	for _, u := range s.uploads {
		out = append(out, UploadInfo{Device: u.Device, Name: u.Meta.Name, Size: u.Meta.Size, Offset: u.offset.Load()})
	}
	return out
}

// UploadInfo is a summary of an upload in progress.
type UploadInfo struct {
	Device string `json:"device"`
	Name   string `json:"name"`
	Size   int64  `json:"size"`
	Offset int64  `json:"offset"`
}

func hashFile(path string) (string, error) {
	f, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer f.Close()
	h := sha256.New()
	if _, err := io.Copy(h, f); err != nil {
		return "", err
	}
	return hex.EncodeToString(h.Sum(nil)), nil
}

var reserved = map[string]bool{
	"CON": true, "PRN": true, "AUX": true, "NUL": true,
	"COM1": true, "COM2": true, "COM3": true, "COM4": true, "COM5": true, "COM6": true, "COM7": true, "COM8": true, "COM9": true,
	"LPT1": true, "LPT2": true, "LPT3": true, "LPT4": true, "LPT5": true, "LPT6": true, "LPT7": true, "LPT8": true, "LPT9": true,
}

// lastPart keeps what follows the last / or \ in a phone-supplied name. It doesn't use
// filepath.Base, which on Windows would read "a:" in "a:b.jpg" as a drive and drop it.
func lastPart(name string) string {
	if i := strings.LastIndexAny(name, `/\`); i >= 0 {
		return name[i+1:]
	}
	return name
}

// safeName turns a phone-supplied name into one that is safe on Windows, macOS and Linux.
func safeName(name, fallback string) string {
	var b strings.Builder
	for _, r := range name {
		switch {
		case r < 32 || r == 127:
		case strings.ContainsRune(`<>:"/\|?*`, r):
			b.WriteRune('_')
		case unicode.IsPrint(r) || r == ' ':
			b.WriteRune(r)
		}
	}
	out := strings.Trim(b.String(), " .")
	if len(out) > 150 {
		ext := filepath.Ext(out)
		if len(ext) > 16 {
			ext = ""
		}
		out = truncateUTF8(out, 150-len(ext)) + ext
	}
	if out == "" || out == ".keepmyphotos" {
		out = fallback
	}
	base := strings.ToUpper(strings.TrimSuffix(out, filepath.Ext(out)))
	if reserved[base] {
		out = "_" + out
	}
	return out
}

func truncateUTF8(s string, n int) string {
	if len(s) <= n {
		return s
	}
	for n > 0 && n < len(s) && (s[n]&0xC0) == 0x80 {
		n--
	}
	return s[:n]
}

func uniquePath(dir, name string) (string, error) {
	ext := filepath.Ext(name)
	stem := strings.TrimSuffix(name, ext)
	for i := 1; i < 100000; i++ {
		cand := name
		if i > 1 {
			cand = fmt.Sprintf("%s (%d)%s", stem, i, ext)
		}
		p := filepath.Join(dir, cand)
		if _, err := os.Lstat(p); errors.Is(err, os.ErrNotExist) {
			return p, nil
		}
	}
	return "", errors.New("too many files with the same name")
}
