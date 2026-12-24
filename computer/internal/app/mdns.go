package app

import (
	"github.com/grandcat/zeroconf"
)

// Announce lets paired phones find this computer again after the router gives it a new
// address. Phones match the fingerprint before trusting it.
func Announce(name string, httpsPort, httpPort int, fingerprint string) (func(), error) {
	txt := []string{"v=1", "fp=" + fingerprint[:16], "http=" + itoa(httpPort)}
	srv, err := zeroconf.Register(safeName(name, "Computer"), "_keepmyphotos._tcp", "local.", httpsPort, txt, nil)
	if err != nil {
		return func() {}, err
	}
	return srv.Shutdown, nil
}
