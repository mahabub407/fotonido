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
	return filepath.Join(dir, "autostart", "fotonido.desktop")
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
	if err := os.MkdirAll(filepath.Dir(desktopPath()), 0o755); err != nil {
		return err
	}
	return os.WriteFile(desktopPath(), []byte(desktopEntry(exe)), 0o644)
}

// Exec is parsed twice: as a desktop-entry string, then as a quoted argument.
// A literal backslash therefore needs four backslashes in the file.
var desktopExecEscapes = strings.NewReplacer(
	`\`, `\\\\`, `"`, `\\"`, "$", `\\$`, "`", "\\\\`", "%", "%%",
	"\n", `\n`, "\r", `\r`, "\t", `\t`,
)

func desktopEntry(exe string) string {
	command := `"` + desktopExecEscapes.Replace(exe) + `"`
	// GLib checks that the first word exists before expanding %% to %.
	// Keep percent paths in an argument to env, which invokes them without a shell.
	if strings.Contains(exe, "%") {
		command = "/usr/bin/env " + command
	}
	return "[Desktop Entry]\nType=Application\nName=Fotonido\nExec=" + command + " --background\nX-GNOME-Autostart-enabled=true\n"
}
