package app

import (
	"bytes"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strconv"
	"strings"
	"testing"
)

type testEnv struct {
	srv    *Server
	plain  *httptest.Server
	secure *httptest.Server
	client *http.Client // pins the certificate like the phone app does
	fp     string
}

func newEnv(t *testing.T) *testEnv {
	t.Helper()
	cfgDir := t.TempDir()
	cfg, err := LoadConfig(cfgDir)
	if err != nil {
		t.Fatal(err)
	}
	cfg.Update(func(s *Settings) { s.BackupDir = t.TempDir(); s.ComputerName = "Home PC" })
	cert, fp, err := LoadOrCreateCert(cfgDir)
	if err != nil {
		t.Fatal(err)
	}
	srv, err := NewServer(cfg, fp)
	if err != nil {
		t.Fatal(err)
	}
	plain := httptest.NewServer(srv.PhoneHandler(false))
	secure := httptest.NewUnstartedServer(srv.PhoneHandler(true))
	secure.TLS = TLSConfig(cert)
	secure.StartTLS()
	t.Cleanup(func() { plain.Close(); secure.Close(); srv.Store().Close() })
	pinned := &http.Client{Transport: &http.Transport{TLSClientConfig: &tls.Config{
		InsecureSkipVerify: true, // we check the fingerprint ourselves, below
		VerifyPeerCertificate: func(raw [][]byte, _ [][]*x509.Certificate) error {
			if len(raw) == 0 || Fingerprint(raw[0]) != fp {
				return errors.New("wrong computer")
			}
			return nil
		},
	}}}
	return &testEnv{srv: srv, plain: plain, secure: secure, client: pinned, fp: fp}
}

func call(t *testing.T, c *http.Client, method, u, token string, body any, hdr map[string]string) (int, map[string]any) {
	t.Helper()
	var rd io.Reader
	switch b := body.(type) {
	case nil:
	case []byte:
		rd = bytes.NewReader(b)
	default:
		j, _ := json.Marshal(b)
		rd = bytes.NewReader(j)
	}
	req, _ := http.NewRequest(method, u, rd)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	for k, v := range hdr {
		req.Header.Set(k, v)
	}
	resp, err := c.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	var out map[string]any
	json.NewDecoder(resp.Body).Decode(&out)
	return resp.StatusCode, out
}

func pairPhone(t *testing.T, e *testEnv, base string, c *http.Client) string {
	t.Helper()
	code, out := call(t, c, "POST", base+"/api/v1/pair", "", map[string]string{
		"secret": e.srv.Cfg.Get().PairSecret, "name": "Rina's phone", "platform": "android",
	}, nil)
	if code != 200 {
		t.Fatalf("pair: %d %v", code, out)
	}
	if out["fingerprint"] != e.fp {
		t.Fatal("fingerprint not returned")
	}
	return out["token"].(string)
}

func TestPairURLHoldsEverythingThePhoneNeeds(t *testing.T) {
	e := newEnv(t)
	u, err := url.Parse(e.srv.PairURL("192.168.1.20"))
	if err != nil {
		t.Fatal(err)
	}
	if u.Scheme != "http" || u.Host != "192.168.1.20:8765" {
		t.Fatalf("url %s", u)
	}
	q, _ := url.ParseQuery(u.Fragment)
	if q.Get("k") != e.srv.Cfg.Get().PairSecret || q.Get("fp") != e.fp || q.Get("s") != "8766" || q.Get("n") != "Home PC" {
		t.Fatalf("fragment %v", q)
	}
}

func TestFullBackupOverEncryptedPort(t *testing.T) {
	e := newEnv(t)
	base := e.secure.URL
	tok := pairPhone(t, e, base, e.client)

	data := randBytes(t, 3_000_000)
	meta := map[string]any{"id": "42", "name": "VID_1.mp4", "size": len(data), "sha256": sum(data), "taken": 1700000000000}

	code, out := call(t, e.client, "POST", base+"/api/v1/check", tok, map[string]any{"items": []any{meta}}, nil)
	if code != 200 || len(out["have"].([]any)) != 0 {
		t.Fatalf("check %d %v", code, out)
	}
	code, out = call(t, e.client, "POST", base+"/api/v1/uploads", tok, meta, nil)
	if code != 200 {
		t.Fatalf("begin %d %v", code, out)
	}
	id := out["uploadId"].(string)
	off := 0
	for off < len(data) {
		end := off + 1_000_000
		if end > len(data) {
			end = len(data)
		}
		code, out = call(t, e.client, "PATCH", base+"/api/v1/uploads/"+id, tok, data[off:end], map[string]string{"Upload-Offset": strconv.Itoa(off)})
		if code != 200 {
			t.Fatalf("chunk %d %v", code, out)
		}
		off = end
	}
	if out["done"] != true || out["sha256"] != sum(data) {
		t.Fatalf("final %v", out)
	}
	code, out = call(t, e.client, "POST", base+"/api/v1/check", tok, map[string]any{"items": []any{meta}}, nil)
	if len(out["have"].([]any)) != 1 {
		t.Fatalf("not remembered: %v", out)
	}
	code, out = call(t, e.client, "POST", base+"/api/v1/verify", tok, map[string]any{"sha256": []string{sum(data), sum([]byte("x"))}}, nil)
	if v := out["verified"].([]any); len(v) != 1 || v[0] != sum(data) {
		t.Fatalf("verify %v", out)
	}
}

func TestWrongCertificateIsRefused(t *testing.T) {
	e := newEnv(t)
	other := newEnv(t) // a different computer, for example an impostor on the Wi-Fi
	_, err := e.client.Get(other.secure.URL + "/api/v1/hello")
	if err == nil || !strings.Contains(err.Error(), "wrong computer") {
		t.Fatalf("expected refusal, got %v", err)
	}
}

func TestOffsetMismatchTellsWhereToContinue(t *testing.T) {
	e := newEnv(t)
	tok := pairPhone(t, e, e.plain.URL, http.DefaultClient)
	data := randBytes(t, 10_000)
	_, out := call(t, http.DefaultClient, "POST", e.plain.URL+"/api/v1/uploads", tok, map[string]any{"id": "a.jpg", "name": "a.jpg", "size": len(data)}, nil)
	id := out["uploadId"].(string)
	call(t, http.DefaultClient, "PATCH", e.plain.URL+"/api/v1/uploads/"+id, tok, data[:4000], map[string]string{"Upload-Offset": "0"})
	code, out := call(t, http.DefaultClient, "PATCH", e.plain.URL+"/api/v1/uploads/"+id, tok, data[:4000], map[string]string{"Upload-Offset": "0"})
	if code != 409 || out["offset"].(float64) != 4000 {
		t.Fatalf("%d %v", code, out)
	}
}

func TestAuthAndPairingRules(t *testing.T) {
	e := newEnv(t)
	c := http.DefaultClient
	code, out := call(t, c, "POST", e.plain.URL+"/api/v1/check", "nope", map[string]any{"items": []any{}}, nil)
	if code != 401 || out["error"] != "not_paired" {
		t.Fatalf("%d %v", code, out)
	}
	code, _ = call(t, c, "POST", e.plain.URL+"/api/v1/pair", "", map[string]string{"secret": "wrong"}, nil)
	if code != 403 {
		t.Fatalf("bad secret %d", code)
	}
	tok := pairPhone(t, e, e.plain.URL, c)
	// A new QR code doesn't disconnect phones already added...
	e.srv.Cfg.NewPairSecret()
	code, _ = call(t, c, "POST", e.plain.URL+"/api/v1/check", tok, map[string]any{"items": []any{}}, nil)
	if code != 200 {
		t.Fatalf("after new code %d", code)
	}
	// ...but removing the phone does.
	dev := e.srv.Cfg.Get().Devices[0]
	e.srv.Cfg.RemoveDevice(dev.ID)
	code, _ = call(t, c, "POST", e.plain.URL+"/api/v1/check", tok, map[string]any{"items": []any{}}, nil)
	if code != 401 {
		t.Fatalf("after remove %d", code)
	}
}

func TestTooManyWrongCodesSlowsDown(t *testing.T) {
	e := newEnv(t)
	for i := 0; i < 10; i++ {
		call(t, http.DefaultClient, "POST", e.plain.URL+"/api/v1/pair", "", map[string]string{"secret": fmt.Sprint(i)}, nil)
	}
	code, _ := call(t, http.DefaultClient, "POST", e.plain.URL+"/api/v1/pair", "", map[string]string{"secret": e.srv.Cfg.Get().PairSecret}, nil)
	if code != 429 {
		t.Fatalf("code %d", code)
	}
}

func TestBrowserWayCanBeTurnedOff(t *testing.T) {
	e := newEnv(t)
	e.srv.Cfg.Update(func(s *Settings) { s.AllowBrowser = false })
	code, out := call(t, http.DefaultClient, "POST", e.plain.URL+"/api/v1/pair", "", map[string]string{"secret": e.srv.Cfg.Get().PairSecret}, nil)
	if code != 403 || out["error"] != "browser_off" {
		t.Fatalf("%d %v", code, out)
	}
	// The app's encrypted port still works.
	pairPhone(t, e, e.secure.URL, e.client)
}

func TestPhonePageIsServed(t *testing.T) {
	e := newEnv(t)
	for _, p := range []string{"/", "/phone.js", "/phone.css", "/manifest.json", "/icon.svg"} {
		resp, err := http.Get(e.plain.URL + p)
		if err != nil || resp.StatusCode != 200 {
			t.Fatalf("%s: %v %v", p, err, resp)
		}
		resp.Body.Close()
	}
}

func TestOnlyHomeNetworkAllowed(t *testing.T) {
	e := newEnv(t)
	h := e.srv.PhoneHandler(false)
	for addr, want := range map[string]int{
		"8.8.8.8:5000":      403,
		"192.168.1.7:5000":  200,
		"10.0.0.3:5000":     200,
		"172.20.1.1:5000":   200,
		"100.100.1.1:5000":  403,
		"[2001:db8::1]:500": 403,
	} {
		req := httptest.NewRequest("GET", "/api/v1/hello", nil)
		req.RemoteAddr = addr
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		if rec.Code != want {
			t.Errorf("%s: got %d want %d", addr, rec.Code, want)
		}
	}
}

func TestAdminPageProtections(t *testing.T) {
	e := newEnv(t)
	h := e.srv.AdminHandler(8764)
	do := func(method, target, host string, hdr map[string]string, body string) int {
		req := httptest.NewRequest(method, target, strings.NewReader(body))
		req.Host = host
		for k, v := range hdr {
			req.Header.Set(k, v)
		}
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		return rec.Code
	}
	tok := map[string]string{"X-Admin-Token": e.srv.AdminToken}
	if c := do("GET", "/", "evil.example:8764", nil, ""); c != 403 {
		t.Errorf("rebinding host allowed: %d", c)
	}
	if c := do("GET", "/", "127.0.0.1:8764", nil, ""); c != 200 {
		t.Errorf("page: %d", c)
	}
	if c := do("GET", "/admin/state", "127.0.0.1:8764", nil, ""); c != 403 {
		t.Errorf("state without token: %d", c)
	}
	if c := do("GET", "/admin/state", "127.0.0.1:8764", tok, ""); c != 200 {
		t.Errorf("state with token: %d", c)
	}
	if c := do("POST", "/admin/new-code?t="+e.srv.AdminToken, "127.0.0.1:8764", nil, ""); c != 403 {
		t.Errorf("POST with token only in the address must be refused: %d", c)
	}
	if c := do("GET", "/admin/qr.png?t="+e.srv.AdminToken, "localhost:8764", nil, ""); c != 200 && c != 503 {
		t.Errorf("qr: %d", c)
	}
	old := e.srv.Cfg.Get().PairSecret
	if c := do("POST", "/admin/new-code", "127.0.0.1:8764", tok, ""); c != 200 || e.srv.Cfg.Get().PairSecret == old {
		t.Errorf("new code: %d", c)
	}
	if c := do("POST", "/admin/settings", "127.0.0.1:8764", tok, `{"backupDir":"relative/path"}`); c != 400 {
		t.Errorf("relative folder: %d", c)
	}
	nd := t.TempDir()
	body, _ := json.Marshal(map[string]string{"backupDir": nd})
	if c := do("POST", "/admin/settings", "127.0.0.1:8764", tok, string(body)); c != 200 || e.srv.Store().Root() != nd {
		t.Errorf("change folder: %d %s", c, e.srv.Store().Root())
	}
}

func TestDiskFullMessage(t *testing.T) {
	e := newEnv(t)
	tok := pairPhone(t, e, e.plain.URL, http.DefaultClient)
	e.srv.Store().freeSpace = func(string) (uint64, error) { return 100 << 20, nil }
	code, out := call(t, http.DefaultClient, "POST", e.plain.URL+"/api/v1/uploads", tok, map[string]any{"id": "a", "name": "a.jpg", "size": 1000}, nil)
	if code != 507 || out["error"] != "disk_full" {
		t.Fatalf("%d %v", code, out)
	}
}

func TestConfigSurvivesRestart(t *testing.T) {
	dir := t.TempDir()
	c1, _ := LoadConfig(dir)
	_, tok, err := c1.Pair(c1.Get().PairSecret, "  ", "weird")
	if err != nil {
		t.Fatal(err)
	}
	c2, err := LoadConfig(dir)
	if err != nil {
		t.Fatal(err)
	}
	d := c2.DeviceForToken(tok)
	if d == nil || d.Name != "Phone" || d.Platform != "browser" {
		t.Fatalf("%+v", d)
	}
	_, _, _ = c2.Pair(c2.Get().PairSecret, "Phone", "ios")
	if n := c2.Get().Devices[1].Name; n != "Phone 2" {
		t.Fatalf("second name %q", n)
	}
	_, fp1, _ := LoadOrCreateCert(dir)
	_, fp2, _ := LoadOrCreateCert(dir)
	if fp1 != fp2 || len(fp1) != 64 {
		t.Fatal("certificate must stay the same between runs")
	}
}
