// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"
import "core:fmt"
import "core:strconv"
import "core:strings"

Attribute_Record :: struct {
	list:                         mission.Attribute_List,
	count_at, count_end, entries: int,
}

attribute_leaf :: proc(
	r: ^Reader,
	list: ^mission.Attribute_List,
	path: string,
	kind: u8,
	depth: int,
) -> bool {
	if depth > 128 || len(path) > 512 || r.err != .None {return false}
	start := r.at
	value: string
	buffer: [64]u8
	switch kind {
	case 0, 4:
		value = text(r)
	case 1:
		v := transmute(f32)u32(word(r))
		// Eden uses -FLT_MAX for unspecified waypoint altitude.
		if !(abs(v) <= 3.4e38) {return r.err == .None}
		value, _ = strconv.write_float(buffer[:], f64(v), 'g', -1, 32, {})
	case 2:
		value = fmt.bprintf(buffer[:], "%d", i32(word(r)))
	case 3:
		n := count(r)
		for i in 0 ..< n {
			child := fmt.aprintf("%s[%d]", path, i)
			defer delete(child)
			element := octet(r)
			if !attribute_leaf(r, list, child, element, depth + 1) {return false}
		}
		return r.err == .None
	case:
		return false
	}
	return(
		r.err == .None &&
		mission.add_attribute(list, path, value, kind == 1 || kind == 2, {start, r.at, kind}) \
	)
}

Attribute_Child :: struct {
	name: string,
	at:   int,
}

// This second pass is limited to the already validated item body. Recheck
// offsets so nested arrays and classes cannot escape their containing item.
attribute_block :: proc(
	r: ^Reader,
	a: ^Attribute_Record,
	kind, prefix: string,
	depth: int,
) -> bool {
	if depth > 128 || len(prefix) > 512 || text(r) != "" {return false}
	start := r.at
	entries := count(r)
	after := r.at
	children: [dynamic]Attribute_Child
	defer delete(children)
	for _ in 0 ..< entries {
		entry := octet(r)
		subtype := octet(r) if entry == 1 else u8(3)
		name := text(r)
		if r.err != .None ||
		   len(name) == 0 ||
		   len(name) > 256 ||
		   strings.contains_any(name, "/[]") {return false}
		switch entry {
		case 0:
			if len(children) >= 4096 {return false}
			append(&children, Attribute_Child{name, word(r)})
		case 1, 2:
			if !mission.attribute_allowed(name) {skip_value(r, subtype, 0); continue}
			path := mission.attribute_path(prefix, name)
			defer delete(path)
			if !attribute_leaf(r, &a.list, path, subtype, depth + 1) {return false}
		case 3, 4:
		case:
			return false
		}
	}
	cursor := r.at
	if !mission.attribute_defaults(&a.list, kind, prefix, cursor) {return false}
	if a.list.found && a.list.match.start == cursor && a.list.match.end == cursor {
		a.count_at, a.count_end, a.entries = start, after, entries
	}
	end := word(r)
	for child in children {
		if child.at != r.at {return false}
		path := mission.attribute_path(prefix, child.name)
		defer delete(path)
		if !attribute_block(r, a, kind, path, depth + 1) {return false}
	}
	return r.err == .None && end == r.at
}

collect_attributes :: proc(source: string, id: int, l: ^Layout, a: ^Attribute_Record) -> bool {
	if id < 0 {return false}
	d := Duplicate_Binary {
		target       = id,
		inspect_only = true,
	}
	l.duplicate = &d
	defer l.duplicate = nil
	if read_layout(source, l) != .None || d.start == 0 {return false}
	r := Reader {
		data   = source[:d.end],
		at     = d.start,
		budget = 1_000_000,
	}
	return attribute_block(&r, a, d.item.entity.kind, "", 0) && r.at == d.end
}

attributes :: proc(source: string, id: int) -> ([]mission.Attribute, bool) {
	l: Layout
	defer release_layout(&l)
	a: Attribute_Record
	defer mission.release_attributes(&a.list)
	if !collect_attributes(source, id, &l, &a) {return nil, false}
	return mission.take_attributes(&a.list), true
}
