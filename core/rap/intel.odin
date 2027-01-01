// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"
import "core:strings"

Intel_Layout :: struct {
	raw:                                                mission.Intel_Values,
	at, kind:                                           [11]int,
	refs:                                               [dynamic]Reference,
	found:                                              bool,
	count_at, count_end, entries, header_end, body_end: int,
}

intel_scalar :: proc(r: ^Reader, key: string, kind: u8) -> bool {
	i := mission.intel_key(key)
	if i < 0 {return false}
	l := r.intel
	if l.at[i] != 0 || (kind != 1 && kind != 2) {r.err = .Malformed; return true}
	l.at[i] = r.at
	l.kind[i] = r.at - len(key) - 2
	n := word(r)
	if kind == 1 {l.raw[i] = f64(transmute(f32)u32(n))} else {l.raw[i] = f64(i32(n))}
	if !(abs(l.raw[i]) <= 1e8) {r.err = .Malformed}
	return true
}

intel_begin :: proc(r: ^Reader, scope: Scope, start, entries: int) {
	l := r.intel
	if scope == .Intel {
		if l.found {r.err = .Malformed; return}
		l.found = true
	} else if scope != .Mission {return}
	l.count_at, l.count_end, l.entries = start, r.at, entries
}

intel_end :: proc(r: ^Reader, scope: Scope, end: int) {
	l := r.intel
	append(&l.refs, Reference{r.at - 4, end})
	if scope == .Mission || scope == .Intel {
		l.header_end = r.at - 4
		l.body_end = end
	}
}

intel_layout :: proc(source: string, l: ^Intel_Layout) -> bool {
	l.raw = mission.Intel_Defaults
	_, err := parse(source, nil, intel = l)
	if err != .None || l.header_end == 0 {return false}
	append(&l.refs, Reference{12, len(source) - 4})
	_, valid := mission.intel_settings(l.raw)
	return valid
}

read_intel :: proc(source: string) -> (mission.Intel, bool) {
	l: Intel_Layout
	defer delete(l.refs)
	if !intel_layout(source, &l) {return {}, false}
	return mission.intel_settings(l.raw)
}

intel_number :: proc(i: int, value: f64) -> (u8, int) {
	if i < 5 || i >= 9 {return 2, int(value)}
	return 1, int(transmute(u32)f32(value))
}

encode_count :: proc(data: ^[dynamic]u8, n: int) {
	v := n
	for v >= 128 {
		append(data, u8(v & 127) | 128)
		v >>= 7
	}
	append(data, u8(v))
}

with_intel :: proc(source: string, settings: mission.Intel) -> (string, bool) {
	if !mission.intel_valid(settings) {return "", false}
	l: Intel_Layout
	defer delete(l.refs)
	if !intel_layout(source, &l) {return "", false}
	values := mission.intel_changes(l.raw, settings)
	if values == l.raw {return strings.clone(source), true}
	headers, body_bytes: [dynamic]u8
	defer delete(headers)
	defer delete(body_bytes)
	added := 0
	for key, i in mission.Intel_Keys {
		if values[i] == l.raw[i] || l.at[i] != 0 {continue}
		kind, bits := intel_number(i, values[i])
		append(&headers, 1, kind)
		add_bytes(&headers, key)
		append(&headers, 0)
		at := reserve_word(&headers)
		put_word(headers[:], at, bits)
		added += 1
	}
	if !l.found {
		append(&body_bytes, 0, u8(added))
		append(&body_bytes, ..headers[:])
		_ = reserve_word(&body_bytes)
		clear(&headers)
		add_bytes(&headers, "\x00Intel\x00")
		_ = reserve_word(&headers)
		added = 1
	}
	output := splice_intel(source, &l, values, headers[:], body_bytes[:], added)
	check, ok := read_intel(output)
	expected, _ := mission.intel_settings(values)
	if !ok ||
	   check.year != expected.year ||
	   check.month != expected.month ||
	   check.day != expected.day ||
	   check.hour != expected.hour ||
	   check.minute != expected.minute ||
	   f32(check.overcast) != f32(expected.overcast) ||
	   f32(check.rain) != f32(expected.rain) ||
	   f32(check.wind) != f32(expected.wind) ||
	   f32(check.fog) != f32(expected.fog) {
		delete(output)
		return "", false
	}
	return output, true
}

splice_intel :: proc(
	source: string,
	l: ^Intel_Layout,
	values: mission.Intel_Values,
	headers, bodies: []u8,
	added: int,
) -> string {
	count_bytes: [dynamic]u8
	defer delete(count_bytes)
	encode_count(&count_bytes, l.entries + added)
	layout := Layout {
		count_end  = l.count_end,
		header_end = l.header_end,
		body_end   = l.body_end,
	}
	g := Growth{len(count_bytes) - (l.count_end - l.count_at), len(headers), len(bodies)}
	size := len(source) + g.count + g.headers + g.bodies
	if size > 64 << 20 {return ""}
	if !l.found {
		start := l.body_end + g.count + g.headers
		put_word(headers, len(headers) - 4, start)
		put_word(bodies, len(bodies) - 4, start + len(bodies))
	}
	out := make([]u8, size)
	at := copy(out, source[:l.count_at])
	at += copy(out[at:], count_bytes[:])
	at += copy(out[at:], source[l.count_end:l.header_end])
	at += copy(out[at:], headers)
	at += copy(out[at:], source[l.header_end:l.body_end])
	at += copy(out[at:], bodies)
	copy(out[at:], source[l.body_end:])
	for ref in l.refs {
		dest := shift(&layout, g, ref.target)
		if ref.target == l.body_end &&
		   ref.location > l.header_end &&
		   ref.location < l.body_end {dest -= g.bodies}
		put_word(out, shift(&layout, g, ref.location), dest)
	}
	for value, i in values {
		if value == l.raw[i] || l.at[i] == 0 {continue}
		kind, bits := intel_number(i, value)
		out[shift(&layout, g, l.kind[i])] = kind
		put_word(out, shift(&layout, g, l.at[i]), bits)
	}
	return string(out)
}
