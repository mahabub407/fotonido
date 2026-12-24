package app

import (
	"net"
	"sort"
	"strings"
)

// ExtraAddresses are offered first, for networks the automatic check misses
// (set with --address).
var ExtraAddresses []string

// LANAddresses lists this computer's home-network IPv4 addresses, best first.
func LANAddresses() []string {
	out := append([]string{}, ExtraAddresses...)
	// The address used for the default route is usually the Wi-Fi or cable one.
	// Dialing UDP sends no packets; it only asks the system which address it would use.
	if c, err := net.Dial("udp4", "192.0.2.1:9"); err == nil {
		if a, ok := c.LocalAddr().(*net.UDPAddr); ok && isLAN(a.IP) {
			out = append(out, a.IP.String())
		}
		c.Close()
	}
	ifaces, _ := net.Interfaces()
	var rest []string
	for _, ifc := range ifaces {
		if ifc.Flags&net.FlagUp == 0 || ifc.Flags&net.FlagLoopback != 0 {
			continue
		}
		name := strings.ToLower(ifc.Name)
		virtual := strings.Contains(name, "docker") || strings.Contains(name, "vbox") ||
			strings.Contains(name, "vmnet") || strings.Contains(name, "virtual") ||
			strings.HasPrefix(name, "br-") || strings.HasPrefix(name, "veth") ||
			strings.Contains(name, "tailscale") || strings.HasPrefix(name, "utun")
		addrs, _ := ifc.Addrs()
		for _, a := range addrs {
			ipn, ok := a.(*net.IPNet)
			if !ok || !isLAN(ipn.IP) {
				continue
			}
			s := ipn.IP.String()
			if contains(out, s) || contains(rest, s) {
				continue
			}
			if virtual {
				rest = append(rest, "~"+s)
			} else {
				rest = append(rest, s)
			}
		}
	}
	sort.SliceStable(rest, func(i, j int) bool { return !strings.HasPrefix(rest[i], "~") && strings.HasPrefix(rest[j], "~") })
	for _, r := range rest {
		out = append(out, strings.TrimPrefix(r, "~"))
	}
	return out
}

func isLAN(ip net.IP) bool {
	ip4 := ip.To4()
	return ip4 != nil && ip4.IsPrivate()
}

func contains(xs []string, x string) bool {
	for _, v := range xs {
		if v == x {
			return true
		}
	}
	return false
}

// isLocalRequest is true when the caller is on the home network (or this computer).
func isLocalRequest(remote string) bool {
	host, _, err := net.SplitHostPort(remote)
	if err != nil {
		host = remote
	}
	ip := net.ParseIP(host)
	if ip == nil {
		return false
	}
	return ip.IsLoopback() || ip.IsPrivate() || ip.IsLinkLocalUnicast()
}
