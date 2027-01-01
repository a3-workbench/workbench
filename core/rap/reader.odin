// SPDX-License-Identifier: MPL-2.0
package rap

import "core:strings"

Error :: enum {
	None,
	Unsupported,
	Truncated,
	Malformed,
	Limit,
}

Summary :: struct {
	version, classes, entities, waypoints: int,
}

Reader :: struct {
	intel:    ^Intel_Layout,
	layout:   ^Layout,
	data:     string,
	at:       int,
	err:      Error,
	budget:   int,
	summary:  Summary,
	entities: ^[dynamic]Entity,
	edit:     ^Edit,
}

octet :: proc(r: ^Reader) -> u8 {
	if r.err != .None {return 0}
	if r.at >= len(r.data) {
		r.err = .Truncated
		return 0
	}
	r.at += 1
	return r.data[r.at - 1]
}

word :: proc(r: ^Reader) -> int {
	n: u32
	for shift in 0 ..< 4 {
		n |= u32(octet(r)) << u32(shift * 8)
	}
	return int(n)
}

text :: proc(r: ^Reader) -> string {
	if r.err != .None {return ""}
	start := r.at
	size := strings.index_byte(r.data[start:], 0)
	if size < 0 {
		r.err = .Truncated
		return ""
	}
	r.at += size + 1
	return r.data[start:r.at - 1]
}

// Charge entries before iteration. A bogus count must never control allocation.
count :: proc(r: ^Reader) -> int {
	n: u32
	for i in 0 ..< 5 {
		b := octet(r)
		if r.err != .None {return 0}
		if i == 4 && b > 15 {
			r.err = .Malformed
			return 0
		}
		n |= u32(b & 127) << u32(7 * i)
		if b < 128 {
			if int(n) > r.budget {
				r.err = .Limit
				return 0
			}
			r.budget -= int(n)
			return int(n)
		}
	}
	r.err = .Malformed
	return 0
}

skip_value :: proc(r: ^Reader, kind: u8, depth: int) {
	if r.err != .None {return}
	switch kind {
	case 0, 4:
		text(r)
	case 1, 2:
		word(r)
	case 3:
		if depth >= 128 {
			r.err = .Limit
			return
		}
		length := count(r)
		for _ in 0 ..< length {
			element := octet(r)
			skip_value(r, element, depth + 1)
			if r.err != .None {return}
		}
	case:
		r.err = .Unsupported
	}
}
