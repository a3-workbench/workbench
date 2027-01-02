// SPDX-License-Identifier: MPL-2.0
package mission

import "core:fmt"
import "core:strings"

// Link IDs are independent of entity IDs. A negative ID denotes a staged Sync.
Link :: struct {
	id, a, b: int,
	sync:     bool,
}

Link_Table :: struct {
	rows:             [dynamic]Link,
	next, start, end: int,
}

valid_links :: proc(t: Link_Table) -> bool {
	ids: map[int]bool
	defer delete(ids)
	for row in t.rows {
		if row.id < 0 ||
		   row.id >= t.next ||
		   ids[row.id] ||
		   row.a < 0 ||
		   row.b < 0 ||
		   max(row.a, row.b) > 0x7fffffff {return false}
		ids[row.id] = true
	}
	return t.next <= 0x7fffffff
}

linked :: proc(source: string, id: int) -> bool {
	t, ok := text_links(source)
	defer delete(t.rows)
	if !ok {return true}
	for row in t.rows {if row.a == id || row.b == id {return true}}
	return false
}

link_number :: proc(p: ^Parser, name: string) -> int {
	expect(p, name)
	expect(p, "=")
	n, ok := decimal(p.token.text)
	if !ok {p.err = .Syntax; return -1}
	advance(p)
	expect(p, ";")
	return n
}

open_link_class :: proc(p: ^Parser, name: string) {
	expect(p, "class")
	expect(p, name)
	expect(p, "{")
}

close_link_class :: proc(p: ^Parser) {
	expect(p, "}")
	expect(p, ";")
}

// Keep non-Sync records, including their custom properties, verbatim.
read_link_table :: proc(p: ^Parser, t: ^Link_Table, bodies: ^[dynamic]string) {
	open_link_class(p, "LinkIDProvider")
	t.next = link_number(p, "nextID")
	close_link_class(p)
	open_link_class(p, "Links")
	n := link_number(p, "items")
	for i in 0 ..< n {
		if p.err != .None {return}
		expect(p, "class")
		if !strings.has_prefix(p.token.text, "Item") ||
		   !sequential_item(p.token.text, i) {p.err = .Syntax; return}
		advance(p)
		start := p.token.start
		expect(p, "{")
		row := Link {
			id = link_number(p, "linkID"),
		}
		row.a = link_number(p, "item0")
		row.b = link_number(p, "item1")
		open_link_class(p, "CustomData")
		expect(p, "type")
		expect(p, "=")
		row.sync = p.token.text == `"Sync"`
		value(p, 0)
		expect(p, ";")
		parse_block(p, .Other, 1)
		close_link_class(p)
		close_link_class(p)
		if p.err != .None {return}
		append(&t.rows, row)
		if bodies != nil {append(bodies, p.source[start:p.at - len(p.token.text)])}
	}
	close_link_class(p)
}

scan_link_scope :: proc(p: ^Parser, t: ^Link_Table, bodies: ^[dynamic]string, root: bool) {
	for p.err == .None && p.token.text != "" && p.token.text != "}" {
		start := p.token.start
		class := accept(p, "class")
		name := p.token.text
		advance(p)
		if !class {property(p, nil, name, 0, nil); continue}
		expect(p, "{")
		if root && name == "Mission" {
			scan_link_scope(p, t, bodies, false)
			if t.start == 0 {t.start, t.end = p.token.start, p.token.start}
		} else if !root && name == "Connections" {
			if t.start != 0 {p.err = .Duplicate; return}
			t.start = start
			read_link_table(p, t, bodies)
			expect(p, "}")
			t.end = p.at
			expect(p, ";")
			continue
		} else {parse_block(p, .Other, 1)}
		close_link_class(p)
	}
}

text_links :: proc(source: string, bodies: ^[dynamic]string = nil) -> (Link_Table, bool) {
	if validate(source) != .None {return {}, false}
	p := Parser {
		source = source,
	}
	if strings.has_prefix(source, "\xEF\xBB\xBF") {p.at = 3}
	advance(&p)
	t: Link_Table
	scan_link_scope(&p, &t, bodies, true)
	return t, p.err == .None && t.start != 0 && valid_links(t)
}

// Existing records retain their IDs and order. Removed records leave gaps
// in linkID, while class ItemN numbering remains contiguous.
link_indices :: proc(t: Link_Table, rows: []Link) -> ([dynamic]int, int, bool) {
	indices: [dynamic]int
	i, next := 0, t.next
	for row in rows {
		if row.id < 0 {
			if next >= 0x7fffffff || !row.sync || row.a == row.b {return indices, 0, false}
			append(&indices, -1)
			next += 1
			continue
		}
		for i < len(t.rows) && t.rows[i].id != row.id && t.rows[i].sync {i += 1}
		if i >= len(t.rows) || t.rows[i] != row {return indices, 0, false}
		append(&indices, i)
		i += 1
	}
	for i < len(t.rows) {if !t.rows[i].sync {return indices, 0, false}; i += 1}
	return indices, next, true
}

with_links :: proc(source: string, rows: []Link) -> string {
	bodies: [dynamic]string
	defer delete(bodies)
	t, ok := text_links(source, &bodies)
	defer delete(t.rows)
	if !ok {return ""}
	indices, next, valid := link_indices(t, rows)
	defer delete(indices)
	if !valid {return ""}
	buf: strings.Builder
	defer strings.builder_destroy(&buf)
	fmt.sbprintf(
		&buf,
		"class Connections {{class LinkIDProvider {{nextID=%d;};class Links {{items=%d;\n",
		next,
		len(rows),
	)
	for index, i in indices {
		fmt.sbprintf(&buf, "class Item%d ", i)
		if index >= 0 {strings.write_string(&buf, bodies[index]); continue}
		row := rows[i]
		fmt.sbprintf(
			&buf,
			"{{linkID=%d;item0=%d;item1=%d;class CustomData {{type=\"Sync\";};};\n",
			t.next,
			row.a,
			row.b,
		)
		t.next += 1
	}
	strings.write_string(&buf, "};};\n")
	return patch_routes(source, []Route_Patch{{t.start, t.end, strings.to_string(buf)}})
}
