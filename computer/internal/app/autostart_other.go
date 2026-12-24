//go:build !windows && !darwin

package app

import (
	"os"
	"path/filepath"
	"strings"
)

func desktopPath() string {
	dir := os.Getenv("XDG_CONFIG_HOME")
	if dir == "" {
		home, _ := os.UserHomeDir()
		dir = filepath.Join(home, ".config")
	}
	return filepath.Join(dir, "autostart", "keepmyphotos.desktop")
}

// AutostartEnabled reports whether the app starts when the user signs in.
func AutostartEnabled() bool {
	_, err := os.Stat(desktopPath())
	return err == nil
}

// SetAutostart turns starting with the computer on or off.
func SetAutostart(on bool) error {
	if !on {
		err := os.Remove(desktopPath())
		if os.IsNotExist(err) {
			return nil
		}
		return err
	}
	exe, err := os.Executable()
	if err != nil {
		return err
	}
	q := `"` + strings.ReplaceAll(exe, `"`, `\"`) + `"`
	entry := "[Desktop Entry]\nType=Application\nName=Keep My Photos\nExec=" + q + " --background\nX-GNOME-Autostart-enabled=true\n"
	if err := os.MkdirAll(filepath.Dir(desktopPath()), 0o755); err != nil {
		return err
	}
	return os.WriteFile(desktopPath(), []byte(entry), 0o644)
}
