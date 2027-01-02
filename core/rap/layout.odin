// SPDX-License-Identifier: MPL-2.0
package rap

import "core:strconv"

MAX_ID :: 0x7fff_ffff

Reference :: struct {
	location, target: int,
}

// Locations refer to the source, never the output. The position arrays and
// third-party attributes do not need to be reserialized to add new items.
Layout :: struct {
	links:                                ^Link_Layout,
	duplicate:                            ^Duplicate_Binary,
	refs:                                 [dynamic]Reference,
	ids:                                  map[int]bool,
	next, provider_at:                    int,
	count_at, count_end, items_at, items: int,
	header_end, body_end:                 int,
	entity_count:                         int,
	editor_seen, provider_seen:           bool,
}

@(private)
release_layout :: proc(l: ^Layout) {
	delete(l.refs)
	delete(l.ids)
}

@(private)
begin_class :: proc(r: ^Reader, scope: Scope, depth, start, entries: int) {
	l := r.layout
	if l.links != nil &&
	   scope ==
		   .Mission {l.links.count_at, l.links.count_end, l.links.entries = start, r.at, entries}
	if l.duplicate != nil {dup_begin(l.duplicate, scope, depth, start, r.at)}
	#partial switch scope {
	case .Editor:
		if l.editor_seen {r.err = .Malformed}
		l.editor_seen = true
	case .Provider:
		if l.provider_seen {r.err = .Malformed}
		l.provider_seen = true
	case .Entities:
		if entries < 1 {r.err = .Unsupported; return}
		l.entity_count = -1
		if depth == 2 {
			if l.count_at != 0 {r.err = .Malformed; return}
			l.count_at = start
			l.count_end = r.at
		}
	case:
	}
}

// Only one Entities header is being read at a time. All of its children are
// traversed after record_end captures the enclosing header and item count.
@(private)
layout_scalar :: proc(r: ^Reader, scope: Scope, name: string, kind: u8) -> bool {
	l := r.layout
	if scope == .Provider && name == "nextID" {
		if kind != 2 || l.provider_at != 0 {r.err = .Malformed; return true}
		l.provider_at = r.at
		l.next = max(l.next, word(r))
		return true
	}
	if scope == .Entities {
		if kind != 2 || name != "items" || l.entity_count != -1 {r.err = .Unsupported; return true}
		if d := l.duplicate; d != nil {d.parents[d.depth].items_at = r.at}
		l.entity_count = word(r)
		if l.count_at != 0 && l.header_end == 0 {l.items_at = r.at - 4}
		return true
	}
	return false
}

@(private)
record_child :: proc(r: ^Reader, scope, child: Scope, name: string, offset, index: int) {
	if l := r.layout.links; l != nil && scope == .Mission && name == "Connections" {
		if l.at != 0 {r.err = .Malformed; return}
		l.at = offset
	}
	if scope == .Entities {
		if child != .Item {r.err = .Malformed; return}
		digits: int
		n, ok := strconv.parse_int(name[4:], 10, &digits)
		if !ok || n != index || digits != len(name) - 4 || (digits > 1 && name[4] == '0') {
			r.err = .Malformed
			return
		}
	}
	append(&r.layout.refs, Reference{r.at - 4, offset})
}

@(private)
record_end :: proc(r: ^Reader, scope: Scope, depth, end, entries, children: int) {
	l := r.layout
	if scope == .Entities {
		if d := l.duplicate;
		   d !=
		   nil {h := &d.parents[depth]; h.items, h.header_end, h.body_end = children, r.at - 4, end}
		if l.entity_count != children || entries != children + 1 {r.err = .Malformed; return}
		if depth == 2 {
			l.items = children
			l.header_end = r.at - 4
			l.body_end = end
		}
	}
	if l.links != nil && scope == .Mission {l.links.header_end, l.links.body_end = r.at - 4, end}
	append(&l.refs, Reference{r.at - 4, end})
}

@(private)
finish_item :: proc(r: ^Reader, item: ^Item, depth: int) {
	if r.layout != nil {
		id := item.entity.id
		if item.entity.kind == "" || id < 0 || r.layout.ids[id] {r.err = .Malformed; return}
		if r.layout.duplicate != nil {dup_finish(r, item, depth)}
		r.layout.ids[id] = true
		r.layout.next = max(r.layout.next, id + 1)
	}
	if item.positioned {
		if r.edit != nil {
			r.err = patch_position(r.edit, item^)
		} else if r.entities != nil {
			append(r.entities, item.entity)
		}
	}
}

@(private)
read_layout :: proc(source: string, l: ^Layout) -> Error {
	_, err := parse(source, nil, nil, l)
	if err != .None {return err}
	if l.provider_at == 0 || l.items_at == 0 || l.header_end == 0 {return .Unsupported}
	if l.next > MAX_ID {return .Limit}
	append(&l.refs, Reference{12, len(source) - 4})
	return .None
}

next_id :: proc(source: string) -> (int, Error) {
	l: Layout
	defer release_layout(&l)
	err := read_layout(source, &l)
	if err != .None {return 0, err}
	if l.next >= MAX_ID {return 0, .Limit}
	return l.next, .None
}
