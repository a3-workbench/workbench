// SPDX-License-Identifier: MPL-2.0
package mission

import "core:fmt"
import "core:strings"

// Positive overrides refer to an original member ID plus one. This stays
// stable when inserting another unit changes generated group IDs. Negative
// keys denote new independent teams, allocated on export in source order.
Squad :: struct {
	owner, id: int,
	side:      string,
	members:   [dynamic]int,
	leader:    int,
}

@(private)
plan_squads :: proc(
	nodes: []Route_Node,
	first: int,
	changes: map[int]int,
	teams: ^[dynamic]Squad,
) -> bool {
	next := first
	affected: map[int]int
	defer delete(affected)
	by_id, created: map[int]int
	defer delete(by_id)
	defer delete(created)
	for node, i in nodes {
		if node.id < 0 || node.id in by_id {return false}
		by_id[node.id] = i
	}
	for node in nodes {
		tag, changed := changes[node.id]
		if !changed {continue}
		if tag == 0 ||
		   node.kind != "Object" ||
		   node.parent < 0 ||
		   node.items.start != 0 {return false}
		group := nodes[node.parent]
		if group.kind != "Group" || group.items.start == 0 {return false}
		switch group.side {
		case "West", "East", "Independent", "Civilian":
		case:
			return false
		}
		target := -1
		if tag > 0 {
			peer, ok := by_id[tag - 1]
			if !ok || nodes[peer].kind != "Object" {return false}
			target = nodes[peer].parent
			if target < 0 ||
			   nodes[target].kind != "Group" ||
			   nodes[target].side != group.side ||
			   nodes[target].parent != group.parent {return false}
		}
		for owner in ([2]int{node.parent, target}) {
			if owner < 0 || owner in affected {continue}
			affected[owner] = len(teams^)
			append(
				teams,
				Squad{owner = owner, id = nodes[owner].id, side = group.side, leader = -1},
			)
		}
		if tag < 0 && !(tag in created) {
			if next >= 0x7ffffffe || group.parent >= 0 {return false}
			created[tag] = len(teams^)
			append(teams, Squad{owner = -1, id = next, side = group.side, leader = -1})
			next += 1
		}
	}
	for id in changes {if !(id in by_id) {return false}}
	for pass in 0 ..< 2 {
		for n, i in nodes {
			index, ok := affected[n.parent]
			if !ok {continue}
			target := index
			tag := changes[n.id]
			if tag > 0 {target = affected[nodes[by_id[tag - 1]].parent]}
			if tag < 0 {target = created[tag]}
			if (pass == 0) != (index == target) {continue}
			s := &teams^[target]
			if s.side != nodes[n.parent].side {return false}
			append(&s.members, i)
			if n.kind != "Object" {continue}
			flags, valid := decimal(n.flags.text)
			if !valid && n.flags.start != 0 {return false}
			if s.leader < 0 || (pass == 0 && flags & 2 != 0) {s.leader = i}
		}
	}
	return true
}

@(private)
team_body :: proc(source: string, nodes: []Route_Node, s: Squad) -> string {
	b := strings.builder_make()
	for i, ordinal in s.members {
		n := nodes[i]
		fmt.sbprintf(&b, "\nclass Item%d", ordinal)
		start := n.item_name.start + len(n.item_name.text)
		if n.kind == "Object" {
			flags, _ := decimal(n.flags.text)
			// Mission.sqm bit 1 is IsGroupLeader. Preserve snap and alignment.
			value := flags | 2 if i == s.leader else flags &~ 2
			if flags != value {
				if n.flags.start == 0 {
					strings.write_string(&b, source[start:n.close])
					fmt.sbprintf(&b, " flags=%d; ", value)
					start = n.close
				} else {
					strings.write_string(&b, source[start:n.flags.start])
					fmt.sbprintf(&b, "%d", value)
					start = n.flags.start + len(n.flags.text)
				}
			}
		}
		strings.write_string(&b, source[start:n.end])
	}
	strings.write_string(&b, "\n")
	return strings.to_string(b)
}

@(private)
rewrite_team :: proc(
	source: string,
	nodes: []Route_Node,
	s: Squad,
	patches: ^[dynamic]Route_Patch,
) -> bool {
	g := nodes[s.owner]
	if g.items.start == 0 || g.count == 0 || s.leader < 0 {return false}
	body := team_body(source, nodes, s)
	append(
		patches,
		Route_Patch {
			g.items.start,
			g.items.start + len(g.items.text),
			fmt.aprintf("%d", len(s.members)),
		},
	)
	for n in nodes {
		if n.parent != s.owner {continue}
		append(patches, Route_Patch{n.start, n.end, body})
		body = ""
	}
	return true
}

@(private)
rewrite_groups :: proc(
	source: string,
	nodes: []Route_Node,
	teams: []Squad,
	layout: Insertion,
) -> string {
	patches: [dynamic]Route_Patch
	defer delete(patches)
	defer {for p in patches {if p.replacement != "" {delete(p.replacement)}}}
	links, readable := text_links(source)
	defer delete(links.rows)
	removed: map[int]bool
	defer delete(removed)
	for s in teams {
		if s.owner < 0 {continue}
		if len(s.members) == 0 {
			if nodes[s.owner].parent >= 0 || !readable {return ""}
			for row in links.rows {if row.a == s.id || row.b == s.id {return ""}}
			removed[s.owner] = true
		} else if !rewrite_team(source, nodes, s, &patches) {return ""}
	}
	count := 0
	for n, i in nodes {
		if n.parent != -1 {continue}
		if removed[i] {
			append(&patches, Route_Patch{n.start, n.end, ""})
			continue
		}
		if !sequential_item(n.item_name.text, count) {
			append(
				&patches,
				Route_Patch {
					n.item_name.start,
					n.item_name.start + len(n.item_name.text),
					fmt.aprintf("Item%d", count),
				},
			)
		}
		count += 1
	}
	next := layout.next
	for s in teams {
		if s.owner >= 0 {continue}
		body := team_body(source, nodes, s)
		record := fmt.aprintf(
			"\nclass Item%d {{ dataType=\"Group\"; side=\"%s\"; class Entities {{ items=%d;%s}; class Attributes {{ }; id=%d; };\n",
			count,
			s.side,
			len(s.members),
			body,
			s.id,
		)
		delete(body)
		append(&patches, Route_Patch{layout.close, layout.close, record})
		next += 1
		count += 1
	}
	for t, i in ([2]Token{layout.items, layout.provider}) {
		append(
			&patches,
			Route_Patch {
				t.start,
				t.start + len(t.text),
				fmt.aprintf("%d", count if i == 0 else next),
			},
		)
	}
	return patch_routes(source, patches[:])
}

with_groups :: proc(source: string, changes: map[int]int) -> (string, bool) {
	layout, err := plan_insert(source)
	if err != .None || len(changes) == 0 {return "", false}
	nodes, ok := text_routes(source)
	defer delete(nodes)
	if !ok {return "", false}
	teams: [dynamic]Squad
	defer delete(teams)
	defer {for s in teams {delete(s.members)}}
	if !plan_squads(nodes[:], layout.next, changes, &teams) {return "", false}
	out := rewrite_groups(source, nodes[:], teams[:], layout)
	if out == "" {return "", false}
	read, valid := text_routes(out)
	defer delete(read)
	parents: map[int]int
	defer delete(parents)
	for n in read {if n.parent >= 0 {parents[n.id] = read[n.parent].id}}
	for s in teams {
		for i in s.members {
			parent, found := parents[nodes[i].id]
			if !found || parent != s.id {valid = false}
		}
	}
	if !valid {delete(out); return "", false}
	return out, true
}
