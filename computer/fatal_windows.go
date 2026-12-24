//go:build windows

package main

import "golang.org/x/sys/windows"

// showError shows a message box, since the Windows build has no console window.
func showError(msg string) {
	title, _ := windows.UTF16PtrFromString("Keep My Photos")
	text, _ := windows.UTF16PtrFromString(msg)
	windows.MessageBox(0, text, title, windows.MB_OK|windows.MB_ICONERROR)
}
