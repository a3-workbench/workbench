// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strings"

Waypoint_Keys := [4]string{"type", "speed", "combat", "formation"}
Waypoint_Values :: [4]string

// Group ownership follows the enclosing Entities class, never spatial proximity.
// Node strings borrow the mission snapshot. The caller owns the dynamic array.
Route_Node :: struct {
	start, end:                                   int,
	item_name, flags:                             Token,
	side:                                         string,
	id, parent:                                   int,
	kind:                                         string,
	values:                                       Waypoint_Values,
	fields:                                       [4]Token,
	items:                                        Token,
	count, close:                                 int,
	header_start, header_size, entries, body_end: int,
}

Route_Change :: struct {
	group, id: int, // -1 as waypoint id appends to the group.
	position:  [3]f64,
	values:    Waypoint_Values,
}

route_field :: proc(node: ^Route_Node, key: string, t: Token) -> bool {
	for field, i in Waypoint_Keys {
		if key != field {continue}
		if node.fields[i].start != 0 {return false}
		node.fields[i] = t
		node.values[i] = t.text
	}
	return true
}

route_target :: proc(nodes: []Route_Node, change: Route_Change) -> (Route_Node, bool) {
	if change.group < 0 || change.id < -1 {return {}, false}
	for v in change.position {if !(abs(v) <= 1e8) {return {}, false}}
	for node, i in nodes {
		if node.id != change.group || node.kind != "Group" || node.items.start == 0 {continue}
		target := node
		if change.id >= 0 {
			found := false
			for child in nodes {
				if child.parent == i && child.id == change.id && child.kind == "Waypoint" {
					target = child; found = true; break
				}
			}
			if !found {return {}, false}
		}
		for val, j in change.values {
			if change.id >= 0 && val == target.values[j] {continue}
			if val == "" && change.id < 0 && j > 0 {continue}
			if val == "" || len(val) > 64 {return {}, false}
			for k in 0 ..< len(val) {
				if !letter(val[k]) && !digit(val[k]) && val[k] != ' ' {return {}, false}
			}
		}
		return target, true
	}
	return {}, false
}

Route_Patch :: struct {
	start, end:  int,
	replacement: string,
}

patch_routes :: proc(source: string, edits: []Route_Patch) -> string {
	size := len(source)
	for edit, i in edits {
		size += len(edit.replacement) - (edit.end - edit.start)
		j := i
		for j > 0 && edits[j - 1].start > edit.start {edits[j] = edits[j - 1]; j -= 1}
		edits[j] = edit
	}
	if size <= 0 || size > 32 << 20 {return ""}
	out := make([]u8, size)
	at, cursor := 0, 0
	for e in edits {
		if e.start < cursor || e.end < e.start || e.end > len(source) {delete(out); return ""}
		at += copy(out[at:], source[cursor:e.start])
		at += copy(out[at:], e.replacement)
		cursor = e.end
	}
	copy(out[at:], source[cursor:])
	return string(out)
}

route_text_body :: proc(p: ^Parser, scope: Scope, parent: int, nodes: ^[dynamic]Route_Node) {
	owner := parent
	if scope == .Item {
		owner = len(nodes^)
		append(nodes, Route_Node{parent = parent, id = -1})
	}
	for p.err == .None && p.token.text != "" && p.token.text != "}" {
		start := p.token.start
		is_class := accept(p, "class")
		name := p.token
		key := p.token.text
		advance(p)
		if is_class {
			expect(p, "{")
			child := child_scope(p, scope, key)
			index := len(nodes^)
			if child ==
			   .Other {parse_block(p, .Other, 1)} else {route_text_body(p, child, owner, nodes)}
			expect(p, "}")
			if child == .Item && p.err == .None {
				n := &nodes^[index]
				n.start, n.end, n.item_name = start, p.at, name
			}
		} else {
			if accept(p, "[") {expect(p, "]")}
			expect(p, "=")
			t := p.token
			if scope == .Entities && owner >= 0 && key == "items" {
				node := &nodes^[owner]
				if node.items.start != 0 {p.err = .Duplicate; return}
				node.items = t
				node.count, _ = decimal(t.text)
			}
			if scope == .Item {
				node := &nodes^[owner]
				if key == "flags" {node.flags = t}
				if key == "id" {node.id, _ = decimal(t.text)}
				if len(t.text) > 1 && t.text[0] == '"' {
					t.text = t.text[1:len(t.text) - 1]
					t.start += 1
					if key == "side" {node.side = t.text}
					if key == "dataType" {node.kind = t.text}
					if !route_field(node, key, t) {p.err = .Duplicate; return}
				}
			}
			value(p, 0)
		}
		expect(p, ";")
	}
	if scope == .Entities && owner >= 0 {nodes^[owner].body_end = p.token.start}
	if scope == .Item {nodes^[owner].close = p.token.start}
}

text_routes :: proc(source: string) -> ([dynamic]Route_Node, bool) {
	if _, err := plan_insert(source); err != .None {return nil, false}
	nodes: [dynamic]Route_Node
	p := Parser {
		source = source,
	}
	if strings.has_prefix(source, "\xEF\xBB\xBF") {p.at = 3}
	advance(&p)
	route_text_body(&p, .Root, -1, &nodes)
	if p.err != .None {delete(nodes); return nil, false}
	return nodes, true
}
