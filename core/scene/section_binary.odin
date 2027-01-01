// SPDX-License-Identifier: MPL-2.0
package scene

import "../rap"

@(private)
section_u32 :: proc(data: []u8, n: u32) {
	for i in 0 ..< 4 {data[i] = u8(n >> uint(8 * i))}
}

@(private)
section_binary :: proc(source: string, root: ^Section_Root) -> bool {
	if len(source) < 20 {return false}
	r := rap.Reader {
		data   = source,
		at     = 16,
		budget = 1000000,
	}
	rap.text(&r)
	root.count_at = r.at
	root.entries = rap.count(&r)
	root.count_end = r.at
	for _ in 0 ..< root.entries {
		switch rap.octet(&r) {
		case 0:
			at := r.at
			name := rap.text(&r)
			if !record_section(root, name, at) {return false}
			rap.word(&r)
		case 1:
			kind := rap.octet(&r)
			rap.text(&r)
			rap.skip_value(&r, kind, 0)
		case 2:
			rap.text(&r)
			rap.skip_value(&r, 3, 0)
		case 3, 4:
			rap.text(&r)
		case:
			return false
		}
		if r.err != .None {return false}
	}
	root.end = r.at
	return r.err == .None && rap.word(&r) == len(source) - 4
}

// An empty Intel class inherits defaults. Entities needs an explicit items
// count to support insertion. All raP class addresses are absolute offsets.
@(private)
empty_section :: proc(out: []u8, at: int) -> int {
	intel :: "\x00\x02\x00Intel\x00"
	entities :: "\x00Entities\x00"
	children :: "\x00\x00"
	items :: "\x00\x01\x01\x02items\x00\x00\x00\x00\x00"
	start := at + len(intel) + len(entities) + 12
	last := start + len(children) + 4
	end := last + len(items) + 4
	if len(out) == 0 {return end}
	i := at + copy(out[at:], intel)
	section_u32(out[i:], u32(start))
	i += 4
	i += copy(out[i:], entities)
	section_u32(out[i:], u32(last))
	section_u32(out[i + 4:], u32(end))
	copy(out[start:], children)
	section_u32(out[last - 4:], u32(last))
	copy(out[last:], items)
	section_u32(out[end - 4:], u32(end))
	return end
}

@(private)
add_binary_section :: proc(source: string, root: Section_Root, name: string) -> string {
	l: rap.Intel_Layout
	defer delete(l.refs)
	_, err := rap.parse(source, nil, intel = &l)
	if err != .None {return ""}
	count: [dynamic]u8
	defer delete(count)
	rap.encode_count(&count, root.entries + 1)
	delta := len(count) - (root.count_end - root.count_at)
	head := len(name) + 6
	growth := delta + head
	start := len(source) - 4 + growth
	end := empty_section(nil, start)
	if end + 4 > 32 << 20 {return ""}
	out := make([]u8, end + 4)
	i := copy(out, source[:root.count_at])
	i += copy(out[i:], count[:])
	i += copy(out[i:], source[root.count_end:root.end])
	copy(out[i + 1:], name)
	section_u32(out[i + head - 4:], u32(start))
	copy(out[i + head:], source[root.end:len(source) - 4])
	section_u32(out[12:], u32(end))
	for ref in l.refs {
		// All targets are bodies. Pointer locations in the root header
		// shift only by the variable-length count, before the new entry.
		pos := ref.location + (delta if ref.location < root.end else growth)
		target := end if ref.location == root.end else ref.target + growth
		section_u32(out[pos:], u32(target))
	}
	empty_section(out, start)
	return string(out)
}
