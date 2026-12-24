package app

import (
	"bytes"
	"crypto/subtle"
	"html/template"
	"io/fs"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"time"

	"rsc.io/qr"
)

// AdminHandler serves the computer's own status page. It listens on 127.0.0.1 only.
// Every API call must carry the token that is written into the page, so other web
// sites open in the same browser can't change settings.
func (s *Server) AdminHandler(port int) http.Handler {
	mux := http.NewServeMux()
	static, _ := fs.Sub(webFS, "web/admin")
	page, _ := fs.ReadFile(static, "index.html")
	tmpl := template.Must(template.New("admin").Delims("[[", "]]").Parse(string(page)))
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/" {
			http.FileServer(http.FS(static)).ServeHTTP(w, r)
			return
		}
		var buf bytes.Buffer
		_ = tmpl.Execute(&buf, map[string]string{"Token": s.AdminToken, "Version": Version})
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("Content-Security-Policy", "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; frame-ancestors 'none'")
		w.Write(buf.Bytes())
	})
	mux.Handle("/i18n/", i18nHandler())
	mux.HandleFunc("/admin/qr.png", s.adminOnly(s.qrPNG))
	mux.HandleFunc("/admin/state", s.adminOnly(s.adminState))
	mux.HandleFunc("/admin/settings", s.adminOnly(s.adminSettings))
	mux.HandleFunc("/admin/remove-phone", s.adminOnly(s.adminRemove))
	mux.HandleFunc("/admin/new-code", s.adminOnly(s.adminNewCode))
	mux.HandleFunc("/admin/open-folder", s.adminOnly(s.adminOpenFolder))
	mux.HandleFunc("/admin/quit", s.adminOnly(s.adminQuit))
	allowedHosts := map[string]bool{
		"127.0.0.1:" + itoa(port): true, "localhost:" + itoa(port): true,
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		// Blocks "DNS rebinding", where a web site pretends to be this computer.
		if !allowedHosts[r.Host] {
			http.Error(w, "wrong host", http.StatusForbidden)
			return
		}
		w.Header().Set("X-Frame-Options", "DENY")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		mux.ServeHTTP(w, r)
	})
}

func (s *Server) adminOnly(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		tok := r.Header.Get("X-Admin-Token")
		if tok == "" {
			tok = r.URL.Query().Get("t")
		}
		if subtle.ConstantTimeCompare([]byte(tok), []byte(s.AdminToken)) != 1 {
			http.Error(w, "reload the page", http.StatusForbidden)
			return
		}
		if r.Method == http.MethodPost && r.Header.Get("X-Admin-Token") == "" {
			http.Error(w, "missing header", http.StatusForbidden)
			return
		}
		w.Header().Set("Cache-Control", "no-store")
		next(w, r)
	}
}

func (s *Server) qrPNG(w http.ResponseWriter, r *http.Request) {
	host := r.URL.Query().Get("host")
	addrs := LANAddresses()
	if !contains(addrs, host) {
		if len(addrs) == 0 {
			http.Error(w, "no network", http.StatusServiceUnavailable)
			return
		}
		host = addrs[0]
	}
	code, err := qr.Encode(s.PairURL(host), qr.M)
	if err != nil {
		http.Error(w, err.Error(), 500)
		return
	}
	code.Scale = 8
	w.Header().Set("Content-Type", "image/png")
	w.Write(code.PNG())
}

func (s *Server) adminState(w http.ResponseWriter, r *http.Request) {
	set := s.Cfg.Get()
	st := s.Store()
	files, bytes := st.Stats()
	counts := st.DeviceCounts()
	type phone struct {
		ID       string `json:"id"`
		Name     string `json:"name"`
		Platform string `json:"platform"`
		LastSeen int64  `json:"lastSeen"`
		Files    int    `json:"files"`
	}
	phones := []phone{}
	for _, d := range set.Devices {
		phones = append(phones, phone{d.ID, d.Name, d.Platform, d.LastSeen, counts[d.ID]})
	}
	free, _ := diskFree(st.Root())
	addrs := LANAddresses()
	recent := s.Recent()
	if recent == nil {
		recent = []recentItem{}
	}
	uploads := st.ActiveUploads()
	if uploads == nil {
		uploads = []UploadInfo{}
	}
	writeJSON(w, 200, map[string]any{
		"computer":     set.ComputerName,
		"backupDir":    st.Root(),
		"allowBrowser": set.AllowBrowser,
		"language":     set.Language,
		"autostart":    AutostartEnabled(),
		"addresses":    addrs,
		"files":        files,
		"bytes":        bytes,
		"freeBytes":    free,
		"phones":       phones,
		"recent":       recent,
		"uploads":      uploads,
		"version":      Version,
		"now":          time.Now().UnixMilli(),
	})
}

func (s *Server) adminSettings(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeErr(w, 405, "method", "use POST")
		return
	}
	var req struct {
		BackupDir    *string `json:"backupDir"`
		AllowBrowser *bool   `json:"allowBrowser"`
		Language     *string `json:"language"`
		Autostart    *bool   `json:"autostart"`
		ComputerName *string `json:"computerName"`
	}
	if err := readJSON(r, &req); err != nil {
		writeErr(w, 400, "bad_request", err.Error())
		return
	}
	if req.BackupDir != nil {
		dir := strings.TrimSpace(*req.BackupDir)
		if strings.HasPrefix(dir, "~") {
			if home, err := os.UserHomeDir(); err == nil {
				dir = filepath.Join(home, strings.TrimPrefix(dir, "~"))
			}
		}
		if dir == "" || !filepath.IsAbs(dir) {
			writeErr(w, 400, "bad_folder", "Type the full path of a folder, for example D:\\Photos or /Users/you/Pictures/Phone Backup.")
			return
		}
		if err := s.SetBackupDir(dir); err != nil {
			writeErr(w, 400, "bad_folder", "Can't use that folder: "+err.Error())
			return
		}
	}
	if req.Autostart != nil {
		if err := SetAutostart(*req.Autostart); err != nil {
			writeErr(w, 500, "autostart", "Couldn't change starting with the computer: "+err.Error())
			return
		}
	}
	err := s.Cfg.Update(func(c *Settings) {
		if req.AllowBrowser != nil {
			c.AllowBrowser = *req.AllowBrowser
		}
		if req.Language != nil && (*req.Language == "" || Languages()[*req.Language]) {
			c.Language = *req.Language
		}
		if req.ComputerName != nil {
			if n := strings.TrimSpace(*req.ComputerName); n != "" && len([]rune(n)) <= 40 {
				c.ComputerName = n
			}
		}
	})
	if err != nil {
		writeErr(w, 500, "save", err.Error())
		return
	}
	writeJSON(w, 200, map[string]bool{"ok": true})
}

func (s *Server) adminRemove(w http.ResponseWriter, r *http.Request) {
	var req struct {
		ID string `json:"id"`
	}
	if r.Method != http.MethodPost || readJSON(r, &req) != nil {
		writeErr(w, 400, "bad_request", "bad request")
		return
	}
	if err := s.Cfg.RemoveDevice(req.ID); err != nil {
		writeErr(w, 500, "save", err.Error())
		return
	}
	writeJSON(w, 200, map[string]bool{"ok": true})
}

func (s *Server) adminNewCode(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeErr(w, 405, "method", "use POST")
		return
	}
	if err := s.Cfg.NewPairSecret(); err != nil {
		writeErr(w, 500, "save", err.Error())
		return
	}
	writeJSON(w, 200, map[string]bool{"ok": true})
}

func (s *Server) adminOpenFolder(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeErr(w, 405, "method", "use POST")
		return
	}
	_ = OpenInSystem(s.Store().Root())
	writeJSON(w, 200, map[string]bool{"ok": true})
}

func (s *Server) adminQuit(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeErr(w, 405, "method", "use POST")
		return
	}
	writeJSON(w, 200, map[string]bool{"ok": true})
	if s.Quit != nil {
		go func() { time.Sleep(300 * time.Millisecond); s.Quit() }()
	}
}

// OpenInSystem opens a folder or web address with the computer's own program.
func OpenInSystem(target string) error {
	var cmd *exec.Cmd
	switch runtime.GOOS {
	case "windows":
		if strings.HasPrefix(target, "http") {
			cmd = exec.Command("rundll32", "url.dll,FileProtocolHandler", target)
		} else {
			cmd = exec.Command("explorer", target)
		}
	case "darwin":
		cmd = exec.Command("open", target)
	default:
		cmd = exec.Command("xdg-open", target)
	}
	return cmd.Start()
}
