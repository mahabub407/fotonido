package app

import (
	"crypto/tls"
	"embed"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"log"
	"net"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"sync"
	"time"
)

//go:embed web
var webFS embed.FS

// Version is set at build time.
var Version = "dev"

// Ports used by default. The phone page uses PhonePort; the app uses SecurePort.
const (
	AdminPort  = 8764
	PhonePort  = 8765
	SecurePort = 8766
)

const maxChunk = 64 << 20 // largest piece of a file accepted in one request

// Server ties the store, settings and web pages together.
type Server struct {
	Cfg         *Config
	Fingerprint string
	AdminToken  string
	HTTPPort    int
	HTTPSPort   int
	Quit        func()

	mu    sync.RWMutex
	store *Store

	pairFails   int
	pairBlocked time.Time
	pairMu      sync.Mutex

	recentMu sync.Mutex
	recent   []recentItem
}

type recentItem struct {
	Device string `json:"device"`
	Name   string `json:"name"`
	At     int64  `json:"at"`
}

// NewServer opens the backup folder named in the settings.
func NewServer(cfg *Config, fingerprint string) (*Server, error) {
	st, err := OpenStore(cfg.Get().BackupDir)
	if err != nil {
		return nil, err
	}
	return &Server{
		Cfg: cfg, Fingerprint: fingerprint, AdminToken: randomToken(16),
		HTTPPort: PhonePort, HTTPSPort: SecurePort, store: st,
	}, nil
}

// Store returns the current backup folder's store.
func (s *Server) Store() *Store {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.store
}

// SetBackupDir moves future backups to another folder (files already saved stay put).
func (s *Server) SetBackupDir(dir string) error {
	st, err := OpenStore(dir)
	if err != nil {
		return err
	}
	if err := s.Cfg.Update(func(c *Settings) { c.BackupDir = st.Root() }); err != nil {
		st.Close()
		return err
	}
	s.mu.Lock()
	old := s.store
	s.store = st
	s.mu.Unlock()
	old.Close()
	return nil
}

// PairURL is what the QR code holds. A phone camera opens it as a web page; the app reads
// the secret, certificate fingerprint and secure port from the part after #.
func (s *Server) PairURL(host string) string {
	set := s.Cfg.Get()
	v := url.Values{}
	v.Set("k", set.PairSecret)
	v.Set("fp", s.Fingerprint)
	v.Set("s", strconv.Itoa(s.HTTPSPort))
	v.Set("n", set.ComputerName)
	return fmt.Sprintf("http://%s:%d/#%s", host, s.HTTPPort, v.Encode())
}

// PhoneHandler serves the phone page and the phone API. secure is true on the HTTPS port.
func (s *Server) PhoneHandler(secure bool) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/api/v1/hello", s.hello)
	mux.HandleFunc("/api/v1/pair", s.pair)
	mux.HandleFunc("/api/v1/check", s.auth(s.check))
	mux.HandleFunc("/api/v1/uploads", s.auth(s.begin))
	mux.HandleFunc("/api/v1/uploads/", s.auth(s.writeChunk))
	mux.HandleFunc("/api/v1/verify", s.auth(s.verify))
	static, _ := fs.Sub(webFS, "web/phone")
	files := http.FileServer(http.FS(static))
	mux.Handle("/", files)
	mux.Handle("/i18n/", i18nHandler())
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !isLocalRequest(r.RemoteAddr) {
			http.Error(w, "Keep My Photos only talks to devices on your home network.", http.StatusForbidden)
			return
		}
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Referrer-Policy", "no-referrer")
		w.Header().Set("Cache-Control", "no-store")
		if !secure && strings.HasPrefix(r.URL.Path, "/api/") && !s.Cfg.Get().AllowBrowser {
			writeErr(w, http.StatusForbidden, "browser_off", "Backups from the phone's browser are turned off on this computer. Use the Keep My Photos app.")
			return
		}
		mux.ServeHTTP(w, r)
	})
}


func (s *Server) auth(next func(http.ResponseWriter, *http.Request, *Device)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		tok := strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer ")
		d := s.Cfg.DeviceForToken(tok)
		if d == nil {
			writeErr(w, http.StatusUnauthorized, "not_paired", "This phone isn't connected to this computer any more. Scan the QR code on the computer again.")
			return
		}
		next(w, r, d)
	}
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

func writeErr(w http.ResponseWriter, code int, kind, msg string) {
	writeJSON(w, code, map[string]string{"error": kind, "message": msg})
}

func readJSON(r *http.Request, v any) error {
	return json.NewDecoder(io.LimitReader(r.Body, 8<<20)).Decode(v)
}

func (s *Server) hello(w http.ResponseWriter, r *http.Request) {
	set := s.Cfg.Get()
	files, _ := s.Store().Stats()
	writeJSON(w, 200, map[string]any{
		"app": "keepmyphotos", "version": Version, "computer": set.ComputerName,
		"fingerprint": s.Fingerprint, "files": files, "browserAllowed": set.AllowBrowser,
	})
}

func (s *Server) pair(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeErr(w, 405, "method", "use POST")
		return
	}
	s.pairMu.Lock()
	if time.Now().Before(s.pairBlocked) {
		s.pairMu.Unlock()
		writeErr(w, 429, "slow_down", "Too many wrong codes. Wait a minute and scan again.")
		return
	}
	s.pairMu.Unlock()
	var req struct {
		Secret   string `json:"secret"`
		Name     string `json:"name"`
		Platform string `json:"platform"`
	}
	if err := readJSON(r, &req); err != nil {
		writeErr(w, 400, "bad_request", "bad request")
		return
	}
	d, tok, err := s.Cfg.Pair(req.Secret, req.Name, req.Platform)
	if err != nil {
		s.pairMu.Lock()
		s.pairFails++
		if s.pairFails >= 10 {
			s.pairBlocked = time.Now().Add(time.Minute)
			s.pairFails = 0
		}
		s.pairMu.Unlock()
		writeErr(w, 403, "bad_code", err.Error())
		return
	}
	log.Printf("paired new phone %q (%s)", d.Name, d.Platform)
	writeJSON(w, 200, map[string]any{
		"deviceId": d.ID, "deviceName": d.Name, "token": tok,
		"computer": s.Cfg.Get().ComputerName, "fingerprint": s.Fingerprint,
	})
}

func (s *Server) check(w http.ResponseWriter, r *http.Request, d *Device) {
	var req struct {
		Items []FileMeta `json:"items"`
	}
	if r.Method != http.MethodPost || readJSON(r, &req) != nil || len(req.Items) > 5000 {
		writeErr(w, 400, "bad_request", "bad request")
		return
	}
	hashes := s.Store().Have(d.ID, req.Items)
	have := make([]string, 0, len(hashes))
	for id := range hashes {
		have = append(have, id)
	}
	writeJSON(w, 200, map[string]any{"have": have, "hashes": hashes})
}

func (s *Server) begin(w http.ResponseWriter, r *http.Request, d *Device) {
	var m FileMeta
	if r.Method != http.MethodPost || readJSON(r, &m) != nil {
		writeErr(w, 400, "bad_request", "bad request")
		return
	}
	res, err := s.Store().Begin(d.ID, d.Name, m)
	if err != nil {
		s.storeErr(w, err)
		return
	}
	if res.Done && m.Size == 0 {
		s.noteRecent(d.Name, m.Name)
	}
	writeJSON(w, 200, res)
}

func (s *Server) writeChunk(w http.ResponseWriter, r *http.Request, d *Device) {
	if r.Method != http.MethodPatch && r.Method != http.MethodPut && r.Method != http.MethodPost {
		writeErr(w, 405, "method", "use PATCH")
		return
	}
	id := strings.TrimPrefix(r.URL.Path, "/api/v1/uploads/")
	off, err := strconv.ParseInt(r.Header.Get("Upload-Offset"), 10, 64)
	if err != nil || id == "" {
		writeErr(w, 400, "bad_request", "missing Upload-Offset")
		return
	}
	body := http.MaxBytesReader(w, r.Body, maxChunk)
	cur, res, err := s.Store().Write(id, off, body)
	w.Header().Set("Upload-Offset", strconv.FormatInt(cur, 10))
	if err != nil {
		var mbe *http.MaxBytesError
		if errors.As(err, &mbe) {
			writeJSON(w, 413, map[string]any{"error": "chunk_too_big", "offset": cur, "message": "send smaller pieces"})
			return
		}
		if errors.Is(err, ErrBadOffset) {
			writeJSON(w, 409, map[string]any{"error": "offset", "offset": cur, "message": "continue from offset"})
			return
		}
		s.storeErr(w, err)
		return
	}
	if res != nil {
		s.noteRecent(d.Name, filenameFromPath(res.Path))
		writeJSON(w, 200, res)
		return
	}
	writeJSON(w, 200, map[string]any{"offset": cur, "done": false})
}

func filenameFromPath(p string) string {
	if i := strings.LastIndex(p, "/"); i >= 0 {
		return p[i+1:]
	}
	return p
}

func (s *Server) storeErr(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, ErrDiskFull):
		writeErr(w, 507, "disk_full", "Your computer is nearly full. Free up space on it, then try again.")
	case errors.Is(err, ErrNoUpload):
		writeErr(w, 404, "no_upload", "start the upload again")
	case errors.Is(err, ErrHashMismatch):
		writeErr(w, 422, "damaged", err.Error())
	case errors.Is(err, ErrTooMuchData), errors.Is(err, ErrBadMeta):
		writeErr(w, 400, "bad_request", err.Error())
	default:
		log.Printf("store error: %v", err)
		writeErr(w, 500, "computer_error", "The computer couldn't save the file: "+err.Error())
	}
}

func (s *Server) verify(w http.ResponseWriter, r *http.Request, d *Device) {
	var req struct {
		SHA256 []string `json:"sha256"`
	}
	if r.Method != http.MethodPost || readJSON(r, &req) != nil || len(req.SHA256) > 500 {
		writeErr(w, 400, "bad_request", "bad request (at most 500 files per check)")
		return
	}
	ok := s.Store().Verify(req.SHA256)
	if ok == nil {
		ok = []string{}
	}
	writeJSON(w, 200, map[string]any{"verified": ok})
}

func (s *Server) noteRecent(dev, name string) {
	s.recentMu.Lock()
	defer s.recentMu.Unlock()
	s.recent = append(s.recent, recentItem{Device: dev, Name: name, At: time.Now().UnixMilli()})
	if len(s.recent) > 200 {
		s.recent = s.recent[len(s.recent)-200:]
	}
}

// Recent returns files received in the last day.
func (s *Server) Recent() []recentItem {
	s.recentMu.Lock()
	defer s.recentMu.Unlock()
	cut := time.Now().Add(-24 * time.Hour).UnixMilli()
	var out []recentItem
	for _, r := range s.recent {
		if r.At >= cut {
			out = append(out, r)
		}
	}
	return out
}

// i18nHandler serves the translations shared by the phone page and the computer page.
func i18nHandler() http.Handler {
	sub, _ := fs.Sub(webFS, "web/i18n")
	return http.StripPrefix("/i18n/", http.FileServer(http.FS(sub)))
}

// Languages lists the language codes there are translations for.
func Languages() map[string]bool {
	b, _ := fs.ReadFile(webFS, "web/i18n/languages.json")
	var list []struct {
		Code string `json:"code"`
	}
	_ = json.Unmarshal(b, &list)
	out := map[string]bool{}
	for _, l := range list {
		out[l.Code] = true
	}
	return out
}

// TLSConfig is the HTTPS setup for the app's port.
func TLSConfig(cert tls.Certificate) *tls.Config {
	return &tls.Config{Certificates: []tls.Certificate{cert}, MinVersion: tls.VersionTLS12}
}

// ListenAll starts the phone ports. It returns the listeners so callers can close them.
func (s *Server) ListenAll(cert tls.Certificate) (stop func(), err error) {
	plain, err := net.Listen("tcp4", fmt.Sprintf(":%d", s.HTTPPort))
	if err != nil {
		return nil, err
	}
	secure, err := tls.Listen("tcp4", fmt.Sprintf(":%d", s.HTTPSPort), TLSConfig(cert))
	if err != nil {
		plain.Close()
		return nil, err
	}
	s.HTTPPort = plain.Addr().(*net.TCPAddr).Port
	s.HTTPSPort = secure.Addr().(*net.TCPAddr).Port
	mk := func(h http.Handler) *http.Server {
		return &http.Server{Handler: h, ReadHeaderTimeout: 20 * time.Second, IdleTimeout: 2 * time.Minute}
	}
	h1, h2 := mk(s.PhoneHandler(false)), mk(s.PhoneHandler(true))
	go func() { _ = h1.Serve(plain) }()
	go func() { _ = h2.Serve(secure) }()
	return func() { h1.Close(); h2.Close() }, nil
}
