// SPDX-License-Identifier: MPL-2.0
package main

import "core:os"
import "core:strings"
import "core:sys/linux"

process_ns :: proc() -> (u64, bool) {
	u: linux.RUsage
	if linux.getrusage(.SELF, &u) != .NONE {return 0, false}
	return u64(
			(u.utime.seconds + u.stime.seconds) * 1_000_000 +
			u.utime.microseconds +
			u.stime.microseconds,
		) *
		1000,
		true
}

resident_bytes :: proc() -> u64 {
	f, err := os.open("/proc/self/status")
	if err != nil {return 0}
	defer os.close(f)
	buf: [4096]byte
	n, _ := os.read(f, buf[:])
	at := strings.index(string(buf[:n]), "\nVmRSS:")
	if at < 0 {return 0}
	kb: u64
	for c in buf[at + 7:n] {
		if c == ' ' || c == '\t' {continue}
		if c < '0' || c > '9' {break}
		kb = kb * 10 + u64(c - '0')
	}
	return kb * 1024
}
