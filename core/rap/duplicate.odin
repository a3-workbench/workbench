// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"
import "core:fmt"

Parent_Header :: struct {
	count_at, count_end, items_at, items, header_end, body_end: int,
}

Duplicate_Binary :: struct {
	inspect_only:              bool,
	target, start, end, depth: int,
	nested:                    [129]bool,
	starts:                    [129]int,
	parents:                   [129]Parent_Header,
	header:                    Parent_Header,
	item:                      Item,
}

dup_begin :: proc(d: ^Duplicate_Binary, scope: Scope, depth, start, after: int) {
	d.depth = depth
	if scope == .Item {
		d.starts[depth] = start - 1
		d.nested[depth] = false
	}
	if scope == .Entities {
		d.nested[depth - 1] = true
		d.parents[depth] = Parent_Header {
			count_at  = start,
			count_end = after,
		}
	}
}

dup_finish :: proc(r: ^Reader, item: ^Item, depth: int) {
	d := r.layout.duplicate
	if item.entity.id != d.target {return}
	if d.nested[depth] ||
	   !item.positioned ||
	   (!d.inspect_only && !mission.can_duplicate(item.entity.kind)) {
		r.err = .Unsupported
		return
	}
	d.header = d.parents[depth - 1]
	d.start, d.end = d.starts[depth], r.at
	d.item = item^
}

// Copy the complete class tree and relocate every internal reference,
// including end pointers for nested Attributes and PositionInfo.
dup_body :: proc(source: string, l: ^Layout, base, new_id: int, position: [3]f64) -> ([]u8, bool) {
	d := l.duplicate
	output := make([]u8, d.end - d.start)
	copy(output, source[d.start:d.end])
	for ref in l.refs {
		if ref.location < d.start || ref.location >= d.end {continue}
		if ref.target < d.start || ref.target > d.end {delete(output); return nil, false}
		put_word(output, ref.location - d.start, base + ref.target - d.start)
	}
	put_word(output, d.item.id_offset - d.start, new_id)
	item := d.item
	item.position_offset -= d.start
	positions := [1][3]f64{position}
	edit := Edit {
		bytes     = output,
		positions = positions[:],
	}
	if patch_position(&edit, item) != .None {delete(output); return nil, false}
	return output, true
}

duplicate :: proc(source: string, source_id, new_id: int, position: [3]f64) -> (string, bool) {
	if source_id < 0 || new_id < 0 || new_id >= MAX_ID {return "", false}
	d := Duplicate_Binary {
		target = source_id,
	}
	l := Layout {
		duplicate = &d,
	}
	defer release_layout(&l)
	if read_layout(source, &l) != .None || d.start == 0 || l.ids[new_id] {return "", false}
	h := d.header
	if h.items_at == 0 || h.header_end >= d.start || h.body_end < d.end {return "", false}
	l.count_at, l.count_end, l.items_at = h.count_at, h.count_end, h.items_at
	l.header_end, l.body_end = h.header_end, h.body_end
	count_bytes, header: [dynamic]u8
	defer delete(count_bytes)
	defer delete(header)
	encode_count(&count_bytes, h.items + 2)
	buf: [32]u8
	append(&header, 0)
	add_bytes(&header, fmt.bprintf(buf[:], "Item%d", h.items))
	append(&header, 0)
	ptr := reserve_word(&header)
	g := Growth{len(count_bytes) - (l.count_end - l.count_at), len(header), d.end - d.start}
	size := len(source) + g.count + g.headers + g.bodies
	if size > 64 << 20 {return "", false}
	base := l.body_end + g.count + g.headers
	put_word(header[:], ptr, base)
	body_bytes, ok := dup_body(source, &l, base, new_id, position)
	if !ok {return "", false}
	defer delete(body_bytes)
	output := make([]u8, size)
	at := copy(output, source[:l.count_at])
	at += copy(output[at:], count_bytes[:])
	at += copy(output[at:], source[l.count_end:l.header_end])
	at += copy(output[at:], header[:])
	at += copy(output[at:], source[l.header_end:l.body_end])
	at += copy(output[at:], body_bytes)
	copy(output[at:], source[l.body_end:])
	relocate(&l, g, output, h.items + 1, max(l.next, new_id + 1))
	check: Layout
	defer release_layout(&check)
	if read_layout(string(output), &check) != .None ||
	   !check.ids[new_id] ||
	   check.next != max(l.next, new_id + 1) {
		delete(output)
		return "", false
	}
	return string(output), true
}
