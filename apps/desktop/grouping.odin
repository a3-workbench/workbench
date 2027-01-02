// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "../../core/mission"
import "../../core/scene"

// Consume the placement snapshot. A zero override keeps the original parent.
grouping_export :: proc(m: ^Mission_Map, source: string) -> (string, bool) {
	changes: map[int]int
	defer delete(changes)
	for p in m.points {if p.squad != 0 {changes[p.id] = p.squad}}
	if len(changes) == 0 {return source, true}
	defer delete(source)
	return mission.with_groups(source, changes)
}

squad_members :: proc(m: ^Mission_Map, index: int) -> [dynamic]int {
	if index < 0 || index >= len(m.points) {return nil}
	base, valid := encode_placements(m)
	if !valid {return nil}
	source, ready := grouping_export(m, base)
	if !ready {return nil}
	defer delete(source)
	nodes, ok := scene.routes(source)
	defer delete(nodes)
	if !ok {return nil}
	members: map[int]int
	defer delete(members)
	for n in nodes {
		if n.kind == "Object" && n.parent >= 0 && nodes[n.parent].kind == "Group" {
			members[n.id] = n.parent
		}
	}
	parent, exists := members[m.points[index].id]
	if !exists {return nil}
	result: [dynamic]int
	for p, i in m.points {
		owner, found := members[p.id]
		if found && owner == parent {append(&result, i)}
	}
	return result
}

change_groups :: proc(v: ^Preview, indices: []int, split: bool) {
	m := &v.scene
	if m.dragging || m.selected < 0 || m.selected >= len(m.points) {return}
	if scene.is_binary(string(m.data)) {
		v.status = "Save an unbinarized mission in Eden before regrouping."
		return
	}
	if route_editor.revision > 0 {
		v.status = "Export and reopen the waypoint edits before regrouping."
		return
	}
	anchor := m.points[m.selected]
	if !character(anchor) || len(indices) < (1 if split else 2) {
		v.status = "Select soldiers to split, or two or more to group."
		return
	}
	tag := anchor.squad if anchor.squad != 0 else anchor.id + 1
	fresh := 0
	for p in m.points {fresh = min(fresh, p.squad)}
	batch: [dynamic]history.Transform
	defer delete(batch)
	seen: map[int]bool
	defer delete(seen)
	for i in indices {
		if i < 0 || i >= len(m.points) || !character(m.points[i]) {
			v.status = "Grouping requires soldiers on the same side."
			return
		}
		if seen[i] {continue}
		seen[i] = true
		if !split && i == m.selected {continue}
		before := m.points[i]
		after := before
		if split {fresh -= 1; tag = fresh}
		after.squad = tag
		if before != after {append(&batch, history.Transform{i, before, after})}
	}
	if len(batch) == 0 {v.status = "Group unchanged."; return}
	base, valid := encode_placements(m)
	if !valid {v.status = "Could not verify mission placements."; return}
	for e in batch {m.points[e.index] = e.after}
	output, ok := grouping_export(m, base)
	if !ok {
		for e in batch {m.points[e.index] = e.before}
		v.status = "Check sides and layers. Keep a member in linked groups and groups with routes."
		return
	}
	delete(output)
	history.remember_batch(&m.history, batch[:])
	waypoint_reset()
	v.status =
		"Units split into independent groups." if split else "Units joined the active soldier's group."
}
