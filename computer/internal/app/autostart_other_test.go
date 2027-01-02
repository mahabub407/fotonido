//go:build !windows && !darwin

package app

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestDesktopEntryExec(t *testing.T) {
	for _, tt := range []struct{ name, exe, want string }{
		{"plain", "/opt/fotonido", `"/opt/fotonido"`},
		{"spaces", "/opt/My Photos/fotonido", `"/opt/My Photos/fotonido"`},
		{"quote", `/opt/a"b/fotonido`, `"/opt/a\\"b/fotonido"`},
		{"backtick", "/opt/a`b/fotonido", "\"/opt/a\\\\`b/fotonido\""},
		{"dollar", "/opt/$HOME/fotonido", `"/opt/\\$HOME/fotonido"`},
		{"backslash", `/opt/a\b/fotonido`, `"/opt/a\\\\b/fotonido"`},
		{"field codes", "/opt/100%/%f/%U/fotonido", `/usr/bin/env "/opt/100%%/%%f/%%U/fotonido"`},
		{"punctuation and Unicode", "/opt/வணக்கம் & (a;b)/fotonido", `"/opt/வணக்கம் & (a;b)/fotonido"`},
		{"whitespace", "/opt/a\tb\nc\rd/fotonido", `"/opt/a\tb\nc\rd/fotonido"`},
	} {
		t.Run(tt.name, func(t *testing.T) {
			var exec []string
			for _, line := range strings.Split(desktopEntry(tt.exe), "\n") {
				if strings.HasPrefix(line, "Exec=") {
					exec = append(exec, line)
				}
			}
			want := "Exec=" + tt.want + " --background"
			if len(exec) != 1 || exec[0] != want {
				t.Fatalf("Exec lines = %q, want %q", exec, want)
			}
		})
	}
}

func TestSetAutostart(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("XDG_CONFIG_HOME", dir)
	path := filepath.Join(dir, "autostart", "fotonido.desktop")
	if AutostartEnabled() {
		t.Fatal("autostart should start disabled")
	}
	if err := SetAutostart(true); err != nil {
		t.Fatal(err)
	}
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	exe, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	if !AutostartEnabled() || string(b) != desktopEntry(exe) {
		t.Fatalf("unexpected autostart entry: %q", b)
	}
	for i := 0; i < 2; i++ {
		if err := SetAutostart(false); err != nil {
			t.Fatal(err)
		}
	}
	if AutostartEnabled() {
		t.Fatal("autostart should be disabled")
	}
}
