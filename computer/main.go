// Keep My Photos, computer side: receives photos from phones on the home network.
package main

import (
	"flag"
	"fmt"
	"log"
	"net"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"syscall"
	"time"

	"github.com/mahabub407/keepmyphotos/computer/internal/app"
)

var version = "dev"

func main() {
	background := flag.Bool("background", false, "start without opening the status page")
	configDir := flag.String("config", app.DefaultConfigDir(), "folder for settings")
	backupDir := flag.String("backup-dir", "", "folder to save photos in (changes the saved setting)")
	noMDNS := flag.Bool("no-mdns", false, "don't announce on the local network")
	address := flag.String("address", "", "extra address to put in the QR code, if the automatic one is wrong")
	showVersion := flag.Bool("version", false, "print the version")
	adminPort := flag.Int("admin-port", app.AdminPort, "port for the status page (this computer only)")
	httpPort := flag.Int("port", app.PhonePort, "port for phones (browser page)")
	httpsPort := flag.Int("secure-port", app.SecurePort, "port for phones (app, encrypted)")
	flag.Parse()
	app.Version = version
	if *address != "" {
		app.ExtraAddresses = []string{*address}
	}
	if *showVersion {
		fmt.Println("Keep My Photos", version)
		return
	}

	// Only one copy at a time: if it's already running, just show its page.
	adminLn, err := net.Listen("tcp4", fmt.Sprintf("127.0.0.1:%d", *adminPort))
	if err != nil {
		if alreadyRunning(*adminPort) {
			if !*background {
				_ = app.OpenInSystem(fmt.Sprintf("http://127.0.0.1:%d/", *adminPort))
			}
			return
		}
		fatal("Keep My Photos can't start because port %d is in use by another program.\n\n%v", *adminPort, err)
	}

	setupLog(*configDir)
	log.Printf("Keep My Photos %s starting", version)
	cfg, err := app.LoadConfig(*configDir)
	if err != nil {
		fatal("Keep My Photos can't read its settings in %s.\n\n%v", *configDir, err)
	}
	if *backupDir != "" {
		abs, _ := filepath.Abs(*backupDir)
		_ = cfg.Update(func(s *app.Settings) { s.BackupDir = abs })
	}
	cert, fp, err := app.LoadOrCreateCert(*configDir)
	if err != nil {
		fatal("Keep My Photos can't make its security certificate.\n\n%v", err)
	}
	srv, err := app.NewServer(cfg, fp)
	if err != nil {
		fatal("Keep My Photos can't use the backup folder %s.\n\n%v", cfg.Get().BackupDir, err)
	}
	srv.HTTPPort, srv.HTTPSPort = *httpPort, *httpsPort
	stopPhones, err := srv.ListenAll(cert)
	if err != nil {
		fatal("Keep My Photos can't listen for phones (ports %d and %d may be in use).\n\n%v", *httpPort, *httpsPort, err)
	}

	stopMDNS := func() {}
	if !*noMDNS {
		if stop, err := app.Announce(cfg.Get().ComputerName, srv.HTTPSPort, srv.HTTPPort, fp); err == nil {
			stopMDNS = stop
		} else {
			log.Printf("mDNS announce failed (phones can still use the address): %v", err)
		}
	}

	done := make(chan struct{})
	quit := func() {
		select {
		case <-done:
		default:
			close(done)
		}
	}
	srv.Quit = quit
	admin := &http.Server{Handler: srv.AdminHandler(*adminPort), ReadHeaderTimeout: 10 * time.Second}
	go func() { _ = admin.Serve(adminLn) }()

	url := fmt.Sprintf("http://127.0.0.1:%d/", *adminPort)
	log.Printf("status page %s, phones on %v ports %d/%d, saving to %s", url, app.LANAddresses(), srv.HTTPPort, srv.HTTPSPort, cfg.Get().BackupDir)
	if !*background {
		_ = app.OpenInSystem(url)
	}

	sig := make(chan os.Signal, 1)
	signal.Notify(sig, os.Interrupt, syscall.SIGTERM)
	tick := time.NewTicker(time.Minute)
	defer tick.Stop()
loop:
	for {
		select {
		case <-sig:
			break loop
		case <-done:
			break loop
		case <-tick.C:
			_ = cfg.SaveSeen()
		}
	}
	log.Printf("stopping")
	_ = cfg.SaveSeen()
	stopMDNS()
	stopPhones()
	admin.Close()
	srv.Store().Close()
}

func alreadyRunning(port int) bool {
	c := http.Client{Timeout: 2 * time.Second}
	r, err := c.Get(fmt.Sprintf("http://127.0.0.1:%d/icon.svg", port))
	if err != nil {
		return false
	}
	r.Body.Close()
	return r.StatusCode == 200
}

func setupLog(dir string) {
	_ = os.MkdirAll(dir, 0o700)
	p := filepath.Join(dir, "keepmyphotos.log")
	if st, err := os.Stat(p); err == nil && st.Size() > 5<<20 {
		_ = os.Rename(p, p+".old")
	}
	f, err := os.OpenFile(p, os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o600)
	if err != nil {
		return
	}
	if isTerminal() {
		log.SetOutput(multiWriter{f, os.Stderr})
	} else {
		log.SetOutput(f)
	}
}

type multiWriter [2]interface{ Write([]byte) (int, error) }

func (m multiWriter) Write(b []byte) (int, error) {
	m[1].Write(b)
	return m[0].Write(b)
}

func isTerminal() bool {
	st, err := os.Stderr.Stat()
	return err == nil && st.Mode()&os.ModeCharDevice != 0
}

func fatal(format string, args ...any) {
	msg := fmt.Sprintf(format, args...)
	log.Print(msg)
	showError(msg)
	os.Exit(1)
}
