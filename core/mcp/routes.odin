// SPDX-License-Identifier: MPL-2.0
package mcp

import "../mission"
import "../scene"
import "core:encoding/json"
import "core:fmt"
import "core:strings"

mission_detail :: proc(
	s: ^Server,
	name: string,
	a: json.Object,
	offset, limit: int,
) -> (
	string,
	bool,
) {
	source, ok := read(s, text(a, "path"), true)
	if !ok {return "Cannot read SQM", true}
	defer delete(source)
	if name == "attributes" {return attributes(source, a, offset, limit)}
	group := int(number(a, "group_id", -1))
	if "group_id" in a && group < 0 {return "Expected nonnegative group_id", true}
	nodes, parsed := scene.routes(source)
	defer delete(nodes)
	if !parsed {return "Expected an Eden v54 mission with an item ID provider", true}
	if group < 0 {return groups(nodes[:], offset, limit)}
	index := -1
	for node, i in nodes {
		if node.id != group {continue}
		if index != -1 || node.kind != "Group" {return "Expected a unique group ID", true}
		index = i
	}
	if index < 0 {return "Group not found", true}
	if name == "routes" {return stops(nodes[:], index, offset, limit)}
	return edit_waypoint(s, source, a, nodes[:], index)
}

attributes :: proc(source: string, a: json.Object, offset, limit: int) -> (string, bool) {
	if !("id" in a) {
		if "contains" in a ||
		   "limit" in a ||
		   "offset" in a {return "Supply id to filter entity fields", true}
		intel, ok := scene.read_intel(source)
		if !ok {return "Cannot read mission settings", true}
		return encode(intel), false
	}
	id := int(number(a, "id"))
	if id < 0 {return "Invalid entity ID", true}
	fields, ok := scene.attributes(source, id)
	defer mission.destroy_attributes(fields)
	if !ok {return "Cannot read entity attributes", true}
	filter := text(a, "contains")
	page := make([dynamic]mission.Attribute, 0, limit, context.temp_allocator)
	total, bytes := 0, 0
	for field in fields {
		if !strings.contains(field.path, filter) {continue}
		if total >= offset && len(page) < limit && bytes < 8000 {
			entry := field
			entry.value = short(field.value, 360)
			bytes += len(entry.path) + len(entry.value)
			append(&page, entry)
		}
		total += 1
	}
	return encode(struct {
			fields: []mission.Attribute,
			total:  int,
		}{page[:], total}), false
}

Group :: struct {
	id, members, waypoints: int,
}

groups :: proc(nodes: []mission.Route_Node, offset, limit: int) -> (string, bool) {
	page := make([dynamic]Group, 0, limit, context.temp_allocator)
	indices: map[int]int
	defer delete(indices)
	total := 0
	for n, i in nodes {
		if n.kind != "Group" {continue}
		if total >= offset && len(page) < limit {
			indices[i] = len(page)
			append(&page, Group{id = n.id})
		}
		total += 1
	}
	for n in nodes {
		i, ok := indices[n.parent]
		if !ok {continue}
		if n.kind == "Object" {page[i].members += 1}
		if n.kind == "Waypoint" {page[i].waypoints += 1}
	}
	return encode(struct {
			groups: []Group,
			total:  int,
		}{page[:], total}), false
}

Stop :: struct {
	id:                       int,
	type_name:                string `json:"type"`,
	speed, combat, formation: string,
}

stops :: proc(nodes: []mission.Route_Node, index, offset, limit: int) -> (string, bool) {
	page := make([dynamic]Stop, 0, limit, context.temp_allocator)
	total := 0
	for n in nodes {
		if n.parent != index || n.kind != "Waypoint" {continue}
		if total >= offset && len(page) < limit {
			v := n.values
			append(
				&page,
				Stop{n.id, short(v[0], 64), short(v[1], 64), short(v[2], 64), short(v[3], 64)},
			)
		}
		total += 1
	}
	return encode(struct {
				waypoints: []Stop,
				total:     int,
			}{page[:], total}), false
}

edit_waypoint :: proc(
	s: ^Server,
	source: string,
	a: json.Object,
	nodes: []mission.Route_Node,
	index: int,
) -> (
	string,
	bool,
) {
	change := mission.Route_Change {
		group = nodes[index].id,
		id    = -1,
	}
	id := int(number(a, "id"))
	if "id" in a {
		if id < 0 ||
		   "east" in a ||
		   "north" in a ||
		   "elevation" in
			   a {return "Supply a valid ID and use edit_mission to move a waypoint", true}
		for n in nodes {
			if n.id != id {continue}
			if change.id >= 0 ||
			   n.parent != index ||
			   n.kind != "Waypoint" {return "Expected a unique waypoint in this group", true}
			change.id = id
			change.values = n.values
		}
		if change.id < 0 {return "Waypoint not found", true}
	} else {
		if !("east" in a &&
			   "elevation" in a &&
			   "north" in a) {return "Supply east, elevation and north to append", true}
		change.position = {number(a, "east"), number(a, "elevation"), number(a, "north")}
		change.values[0] = "Move"
		next, ok := scene.next_id(source)
		if !ok {return "Cannot allocate an entity ID", true}
		id = next
	}
	original := change.values
	for key, i in mission.Waypoint_Keys {
		if !(key in a) {continue}
		value := text(a, key)
		if value == "" ||
		   len(value) > 64 ||
		   strings.trim_space(value) != value {return "Invalid waypoint field", true}
		change.values[i] = value
	}
	if change.id >= 0 && original == change.values {return "No change requested", true}
	out, ok := scene.with_waypoint(source, change)
	if !ok {return "Cannot apply waypoint changes", true}
	defer delete(out)
	message, failed := write(s, text(a, "output"), out, true)
	if failed {return message, true}
	return fmt.tprintf("%s, waypoint ID %d", message, id), false
}
