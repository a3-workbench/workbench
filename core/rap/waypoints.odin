// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"

// Called after read_layout validated every class boundary and ID.
route_body :: proc(r: ^Reader, scope: Scope, parent: int, nodes: ^[dynamic]mission.Route_Node) {
	owner := parent
	if scope == .Item {
		owner = len(nodes^)
		append(nodes, mission.Route_Node{parent = parent, id = -1})
	}
	_ = text(r)
	start := r.at
	entries := count(r)
	children: [dynamic]Child
	defer delete(children)
	if owner >= 0 && (scope == .Item || scope == .Entities) {
		node := &nodes^[owner]
		node.header_start, node.header_size, node.entries = start, r.at - start, entries
	}
	for _ in 0 ..< entries {
		switch octet(r) {
		case 0:
			name := text(r)
			child := scope_for(scope, name)
			offset := word(r)
			if child == .Mission ||
			   child == .Item ||
			   child == .Entities {append(&children, Child{offset, child})}
		case 1:
			kind := octet(r)
			name := text(r)
			if scope == .Entities && parent >= 0 && name == "items" {
				node := &nodes^[parent]
				if node.items.start != 0 {r.err = .Malformed; return}
				node.items.start = r.at
				node.count = word(r)
			} else if scope == .Item && name == "id" {
				nodes^[owner].id = word(r)
			} else if scope == .Item && kind == 0 {
				at := r.at
				s := text(r)
				if name == "dataType" {nodes^[owner].kind = s}
				if !mission.route_field(&nodes^[owner], name, {s, at}) {r.err = .Malformed; return}
			} else {skip_value(r, kind, 0)}
		case 2:
			_ = text(r); skip_value(r, 3, 0)
		case 3, 4:
			_ = text(r)
		case:
			r.err = .Malformed
		}
		if r.err != .None {return}
	}
	if owner >= 0 && (scope == .Item || scope == .Entities) {
		node := &nodes^[owner]
		node.close = r.at
		node.body_end = word(r)
	}
	for child in children {
		r.at = child.offset
		route_body(r, child.scope, owner, nodes)
		if r.err != .None {return}
	}
}

binary_routes :: proc(
	source: string,
	layout: ^Layout = nil,
) -> (
	[dynamic]mission.Route_Node,
	bool,
) {
	local: Layout
	defer release_layout(&local)
	l := layout if layout != nil else &local
	if read_layout(source, l) != .None {return nil, false}
	nodes: [dynamic]mission.Route_Node
	r := Reader {
		data   = source,
		at     = 16,
		budget = 1_000_000,
	}
	route_body(&r, .Root, -1, &nodes)
	if r.err != .None {delete(nodes); return nil, false}
	return nodes, true
}
