// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"
import "core:fmt"
import "core:strings"

Link_Layout :: struct {
	at, count_at, count_end, entries, header_end, body_end: int,
	spans:                                                  [dynamic][2]int,
}

link_class :: proc(r: ^Reader, name: string) -> int {
	if octet(r) != 0 || text(r) != name {r.err = .Malformed; return 0}
	return word(r)
}

link_field :: proc(r: ^Reader, name: string) -> int {
	if octet(r) != 1 || octet(r) != 2 || text(r) != name {r.err = .Malformed; return 0}
	return word(r)
}

link_body :: proc(r: ^Reader, at, n: int) -> bool {
	return r.at == at && text(r) == "" && count(r) == n && r.err == .None
}

// read_layout checks every pointer before this pass. Unknown CustomData
// is retained inside the original item span and relocated on export.
binary_links :: proc(source: string, l: ^Layout) -> (mission.Link_Table, bool) {
	meta := l.links
	if read_layout(source, l) != .None || meta.header_end == 0 {return {}, false}
	if meta.at == 0 {return {}, true}
	r := Reader {
		data   = source,
		at     = meta.at,
		budget = 1_000_000,
	}
	if !link_body(&r, meta.at, 2) {return {}, false}
	provider := link_class(&r, "LinkIDProvider")
	links := link_class(&r, "Links")
	t := mission.Link_Table {
		start = meta.at,
		end   = word(&r),
	}
	if !link_body(&r, provider, 1) {return {}, false}
	t.next = link_field(&r, "nextID")
	if word(&r) != links || text(&r) != "" {return {}, false}
	entries := count(&r)
	n := link_field(&r, "items")
	if n + 1 != entries || r.err != .None {return {}, false}
	for i in 0 ..< n {
		if octet(&r) != 0 {return {}, false}
		name := text(&r)
		if !strings.has_prefix(name, "Item") ||
		   !mission.sequential_item(name, i) {return {}, false}
		append(&meta.spans, [2]int{word(&r), 0})
	}
	if word(&r) != t.end {return {}, false}
	for &span in meta.spans {
		if !link_body(&r, span.x, 4) {return t, false}
		row := mission.Link {
			id = link_field(&r, "linkID"),
		}
		row.a = link_field(&r, "item0")
		row.b = link_field(&r, "item1")
		custom := link_class(&r, "CustomData")
		span.y = word(&r)
		if r.at != custom ||
		   text(&r) != "" ||
		   count(&r) < 1 ||
		   octet(&r) != 1 ||
		   octet(&r) != 0 ||
		   text(&r) != "type" {return t, false}
		row.sync = text(&r) == "Sync"
		if r.err != .None || span.y < r.at || span.y > len(source) {return t, false}
		r.at = span.y
		append(&t.rows, row)
	}
	return t, r.at == t.end && mission.valid_links(t)
}

link_word :: proc(b: ^[dynamic]u8, n: int) {
	at := reserve_word(b)
	put_word(b^[:], at, n)
}

write_sync :: proc(b: ^[dynamic]u8, base, id: int, row: mission.Link) {
	add_bytes(b, "\x00\x04\x01\x02linkID\x00")
	link_word(b, id)
	add_bytes(b, "\x01\x02item0\x00")
	link_word(b, row.a)
	add_bytes(b, "\x01\x02item1\x00")
	link_word(b, row.b)
	add_bytes(b, "\x00CustomData\x00")
	link_word(b, base + len(b^) + 8)
	end := reserve_word(b)
	append(b, 0, 1)
	write_control(b, "type", "Sync")
	link_word(b, base + len(b^) + 4)
	put_word(b^[:], end, base + len(b^))
}

encode_links :: proc(
	b: ^[dynamic]u8,
	source: string,
	l: ^Layout,
	t: mission.Link_Table,
	rows: []mission.Link,
	base: int,
) -> bool {
	indices, next, ok := mission.link_indices(t, rows)
	defer delete(indices)
	if !ok {return false}
	add_bytes(b, "\x00\x02\x00LinkIDProvider\x00")
	provider := reserve_word(b)
	add_bytes(b, "\x00Links\x00")
	links := reserve_word(b)
	end := reserve_word(b)
	put_word(b^[:], provider, base + len(b^))
	add_bytes(b, "\x00\x01\x01\x02nextID\x00")
	link_word(b, next)
	link_word(b, base + len(b^) + 4)
	put_word(b^[:], links, base + len(b^))
	append(b, 0)
	encode_count(b, len(rows) + 1)
	add_bytes(b, "\x01\x02items\x00")
	link_word(b, len(rows))
	ptrs := make([]int, len(rows))
	defer delete(ptrs)
	for _, i in rows {
		append(b, 0)
		add_bytes(b, fmt.tprintf("Item%d", i))
		append(b, 0)
		ptrs[i] = reserve_word(b)
	}
	close := reserve_word(b)
	id, ref := t.next, 0
	for index, i in indices {
		at := len(b^)
		put_word(b^[:], ptrs[i], base + at)
		if index < 0 {write_sync(b, base, id, rows[i]); id += 1; continue}
		span := l.links.spans[index]
		add_bytes(b, source[span.x:span.y])
		// Body refs are recorded in increasing location order.
		for ref < len(l.refs) && l.refs[ref].location < span.y {
			p := l.refs[ref]
			ref += 1
			if p.location >=
			   span.x {put_word(b^[:], at + p.location - span.x, base + at + p.target - span.x)}
		}
	}
	put_word(b^[:], close, base + len(b^))
	put_word(b^[:], end, base + len(b^))
	return true
}

with_links :: proc(source: string, rows: []mission.Link) -> string {
	meta: Link_Layout
	defer delete(meta.spans)
	l := Layout {
		links = &meta,
	}
	defer release_layout(&l)
	t, ok := binary_links(source, &l)
	defer delete(t.rows)
	if !ok {return ""}
	b, counts: [dynamic]u8
	defer delete(b)
	defer delete(counts)
	if meta.at == 0 {
		encode_count(&counts, meta.entries + 1)
		header := "\x00Connections\x00\x00\x00\x00\x00"
		base := meta.body_end + len(header) + len(counts) - (meta.count_end - meta.count_at)
		if !encode_links(&b, source, &l, t, rows, base) {return ""}
		h := strings.clone(header)
		defer delete(h)
		put_word(transmute([]u8)h, len(h) - 4, base)
		patches := []mission.Route_Patch {
			{meta.count_at, meta.count_end, string(counts[:])},
			{meta.header_end, meta.header_end, h},
			{meta.body_end, meta.body_end, string(b[:])},
		}
		out := mission.patch_routes(source, patches)
		if out == "" {return ""}
		for p in l.refs {
			target := route_shift(patches, p.target)
			if p.target == meta.body_end &&
			   p.location > meta.header_end &&
			   p.location < meta.body_end {target -= len(b)}
			put_word(transmute([]u8)out, route_shift(patches, p.location), target)
		}
		return out
	}
	if !encode_links(&b, source, &l, t, rows, t.start) {return ""}
	patches := []mission.Route_Patch{{t.start, t.end, string(b[:])}}
	out := mission.patch_routes(source, patches)
	if out == "" {return ""}
	for p in l.refs {
		if p.location >= t.start && p.location < t.end {continue}
		put_word(
			transmute([]u8)out,
			route_shift(patches, p.location),
			route_shift(patches, p.target),
		)
	}
	return out
}
