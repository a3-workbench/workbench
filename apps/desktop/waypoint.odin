// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "../../core/scene"
import "core:strings"

Route_Stop :: struct {
	edit:     mission.Route_Change,
	original: mission.Waypoint_Values,
	point:    int,
}

Route_Group :: struct {
	id, leader, members: int,
	anchor:              int,
	stops:               [dynamic]Route_Stop,
}

Route_State :: struct {
	snapshot:        string,
	active, placing: bool,
	group, stop:     int,
	groups:          [dynamic]Route_Group,
	revision, saved: int,
}
@(private)
route_editor: Route_State

waypoint_dirty :: proc() -> bool {
	return route_editor.revision != route_editor.saved
}

waypoint_saved :: proc() {
	route_editor.saved = route_editor.revision
}

waypoint_reset :: proc() {
	for g in route_editor.groups {delete(g.stops)}
	delete(route_editor.groups)
	delete(route_editor.snapshot)
	route_editor = {}
}

waypoint_load :: proc(m: ^Mission_Map) -> bool {
	base, valid := encode_placements(m)
	if !valid {return false}
	source, ready := grouping_export(m, base)
	if !ready {return false}
	delete(route_editor.snapshot)
	route_editor.snapshot = source
	nodes, ok := scene.routes(source)
	defer delete(nodes)
	if !ok {return false}
	ids: map[int]int
	defer delete(ids)
	for point, i in m.points {ids[point.id] = i}
	groups: map[int]int
	defer delete(groups)
	s := &route_editor
	for n, i in nodes {
		if n.kind != "Group" || n.items.start == 0 {continue}
		groups[i] = len(s.groups)
		append(&s.groups, Route_Group{id = n.id, leader = -1, anchor = -1})
	}
	for n in nodes {
		group, belongs := groups[n.parent]
		point, exists := ids[n.id]
		if !belongs || !exists {continue}
		g := &s.groups[group]
		if point ==
		   m.selected {s.group = group; s.stop = len(g.stops) if n.kind == "Waypoint" else 0}
		if n.kind == "Object" {
			g.members += 1
			if g.leader < 0 {g.leader = point; g.anchor = n.id}
		} else if n.kind == "Waypoint" {
			edit := mission.Route_Change {
				group  = g.id,
				id     = n.id,
				values = n.values,
			}
			append(&g.stops, Route_Stop{edit, n.values, point})
		}
	}
	return len(s.groups) > 0
}

waypoint_toggle :: proc(v: ^Preview) {
	s := &route_editor
	if s.active {s.active = false; s.placing = false; v.scene.pan = false; return}
	if v.scene.dragging {return}
	if s.revision == 0 {waypoint_reset()}
	if len(s.groups) == 0 && !waypoint_load(&v.scene) {
		v.status = "Choose a version 54 mission containing an Eden group."
		return
	}
	desk.mode = .Map_View
	desk.menu = 0
	desk.welcome = false
	desk.placing = 0
	s.active = true
	v.status = "Choose a group and add waypoints on the map."
}

// Resolve new IDs at export after pending prop additions have claimed theirs.
// Existing waypoint positions are already handled by normal mission editing.
waypoint_export :: proc(source: string) -> (string, bool) {
	result := strings.clone(source)
	if route_editor.revision == 0 {return result, true}
	// Groups of newly placed units receive final IDs only on export.
	// Resolve the route by a stable unit ID after subsequent placements.
	nodes, valid := scene.routes(source)
	defer delete(nodes)
	if !valid {delete(result); return "", false}
	parent: map[int]int
	defer delete(parent)
	for n in nodes {
		if n.parent >= 0 && nodes[n.parent].kind == "Group" {parent[n.id] = nodes[n.parent].id}
	}
	for group in route_editor.groups {
		for stop in group.stops {
			if stop.edit.id >= 0 && stop.original == stop.edit.values {continue}
			edit := stop.edit
			if group.anchor >= 0 {
				owner, found := parent[group.anchor]
				if !found {delete(result); return "", false}
				edit.group = owner
			}
			next, ok := scene.with_waypoint(result, edit)
			delete(result)
			if !ok {return "", false}
			result = next
		}
	}
	return result, true
}

route_position :: proc(v: ^Preview, stop: Route_Stop) -> [3]f64 {
	if stop.point < 0 {return stop.edit.position}
	return v.scene.points[stop.point].position
}

route_cycle :: proc(group: ^Route_Group, index, field, direction: int) {
	stop := &group.stops[index]
	choices: []string
	switch field {
	case 0:
		choices = {
			"Move",
			"SeekAndDestroy",
			"Hold",
			"Cycle",
			"Guard",
			"Sentry",
			"Destroy",
			"GetIn",
			"GetOut",
			"Load",
			"Unload",
			"TransportUnload",
			"Join",
			"JoinSilent",
			"Loiter",
			"Support",
		}
	case 1:
		choices = {"LIMITED", "NORMAL", "FULL"}
	case 2:
		choices = {"CARELESS", "SAFE", "AWARE", "COMBAT", "STEALTH"}
	case 3:
		choices = {
			"COLUMN",
			"STAG COLUMN",
			"WEDGE",
			"ECH LEFT",
			"ECH RIGHT",
			"VEE",
			"LINE",
			"FILE",
			"DIAMOND",
		}
	}
	current := stop.edit.values[field]
	next := 0
	for value, i in choices {
		if value == current {next = (i + len(choices) + direction) % len(choices); break}
	}
	stop.edit.values[field] = choices[next]
	route_editor.revision += 1
}
