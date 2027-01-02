// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "../../core/mission"
import "../../core/scene"

Entity_Clipboard :: struct {
	valid, original: bool,
	item:            mission.Entity,
	source:          int,
	count:           int,
}

copy_entity :: proc(v: ^Preview) -> bool {
	m := &v.scene
	if m.selected < 0 {v.status = "Select an entity to copy."; return false}
	p := m.points[m.selected]
	if p.id < 0 || (p.kind != "Object" && p.kind != "Marker" && p.kind != "Trigger") {
		v.status = "Select an object, character, marker or trigger."
		return false
	}
	id, clone := m.duplicates[p.id]
	if !clone {id = p.id}
	m.clipboard = {true, clone || m.selected < m.original_count, p, id, 0}
	v.status = "Entity copied. Ctrl+V pastes at the pointer."
	return true
}

paste_entity :: proc(v: ^Preview, offset: bool) {
	m := &v.scene
	clip := &m.clipboard
	if !clip.valid {v.status = "Copy an entity first."; return}
	if m.next_id < 0 {
		id, ok := scene.next_id(string(m.data))
		if !ok {v.status = "Cannot allocate an ID in this mission."; return}
		m.next_id = id
	}
	if m.next_id >= 0x7fffffff {v.status = "No free entity IDs."; return}
	p := clip.item
	p.id = m.next_id
	a := layout()
	if offset || !inside(a) {
		p.position.x += f64(clip.count + 1) * 3
	} else {
		pos := point_on_map(m, map_area(a))
		if inside(camera_area(a)) {
			ok: bool
			pos, ok = terrain_hit(camera_area(a), active_heights(), desk.camera, desk.x, desk.y)
			if !ok {v.status = "Point at the terrain to paste."; return}
		}
		p.position.x = pos.x
		p.position.z = pos.z
	}
	if desk.snap {p.position.x = snap_position(p.position.x); p.position.z = snap_position(p.position.z)}
	if abs(p.position.x) > 1e8 || abs(p.position.z) > 1e8 {return}
	if has_elevation(v) {
		before, first := map_elevation(v, clip.item.position.x, clip.item.position.z)
		after, second := map_elevation(v, p.position.x, p.position.z)
		if first && second {p.position.y += after - before}
	}
	if clip.original {m.duplicates[p.id] = clip.source}
	m.next_id += 1
	clip.count += 1
	history.add(&m.history, &m.points, p)
	for i in 0 ..< len(m.edits) {edit := m.edits[i]; if edit.id == clip.item.id {record_attribute(m, p.id, edit.path, edit.value)}}
	clear(&m.companions); m.selected = len(m.points) - 1
	desk.placing = 0
	desk.search = ""
	reveal_selection = true
	refresh_bounds(m)
	v.status = "Entity duplicated. Review names and player roles before export."
}

encode_placements :: proc(m: ^Mission_Map) -> (string, bool) {
	base := make([dynamic]mission.Entity, 0, len(m.points))
	defer delete(base)
	for p in m.points {if !(p.id in m.duplicates) {clean := p; clean.squad = 0; clean.yaw_delta = 0; append(&base, clean)}}
	out, err := scene.serialize(string(m.data), base[:], m.original_count)
	if err != .None {return "", false}
	for p in m.points {
		parent, found := m.duplicates[p.id]
		if !found {continue}
		next, ok := scene.duplicate(out, parent, p.id, p.position)
		delete(out)
		if !ok {return "", false}
		out = next
	}
	return out, true
}

encode_map :: proc(m: ^Mission_Map) -> (string, bool) {
	out, ok := active_map(m)
	if !ok {return "", false}
	if m.env.current != m.env.initial {
		next, updated := scene.with_intel(out, m.env.current)
		delete(out)
		if !updated {return "", false}
		out = next
	}
	out, ok = grouping_export(m, out)
	if !ok {return "", false}
	result, valid := waypoint_export(out)
	delete(out)
	if valid && m.links.edited {
		next, updated := export_sync(m, result)
		delete(result)
		if !updated {return "", false}
		result = next
	}
	if valid &&
	   m.chapter !=
		   0 {next, saved := scene.restore_section(result, m.chapter); delete(result); return next, saved}
	return result, valid
}
