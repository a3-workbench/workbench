// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "../../core/mission"
import "../../core/scene"
import "core:fmt"
import "core:math"
import sdl "vendor:sdl3"

select_point :: proc(
	m: ^Mission_Map,
	index: int,
	mods: type_of(sdl.GetModState()),
	moving: bool,
) -> bool {
	return update_selection(m, index, mods & (sdl.KMOD_CTRL | sdl.KMOD_SHIFT) != {}, moving)
}

// The last click is the active entity and the target of a group command.
update_selection :: proc(m: ^Mission_Map, index: int, toggle, moving: bool) -> bool {
	if index < 0 ||
	   m.selected < 0 ||
	   !toggle && !(moving && (m.selected == index || m.companions[index])) {
		clear(&m.companions)
		m.selected = index
		return true
	}
	if toggle && m.selected == index {
		m.selected = -1
		for i in m.companions {m.selected = i; break}
		delete_key(&m.companions, m.selected)
		return false
	}
	was_selected := m.companions[index]
	delete_key(&m.companions, index)
	if was_selected && toggle {return false}
	if m.selected != index {m.companions[m.selected] = true}
	m.selected = index
	return !toggle
}

selected_points :: proc(m: ^Mission_Map) -> []int {
	if m.selected < 0 {return nil}
	ids := make([]int, 1 + len(m.companions), context.temp_allocator)
	ids[0] = m.selected
	n := 1
	for i in m.companions {ids[n] = i; n += 1}
	return ids
}

formation_command :: proc(v: ^Preview, cmd: Command) {
	m := &v.scene
	if m.selected < 0 {v.status = "Select a mission entity first."; return}
	ids := selected_points(m)
	#partial switch cmd {
	case .Select_Group:
		members := squad_members(m, m.selected)
		defer delete(members)
		if len(members) == 0 {v.status = "This entity has no group."; return}
		clear(&m.companions)
		for i in members {if i != m.selected {m.companions[i] = true}}
	case .Join_Group, .Split_Group:
		change_groups(v, ids, cmd == .Split_Group)
	case .Toggle_Sync:
		if len(ids) !=
		   2 {v.status = "Ctrl-click a second entity to toggle synchronization."; return}
		toggle_sync(v, ids[0], ids[1])
	case .Rotate_Left, .Rotate_Right:
		if !rotate_formation(m, ids, math.PI / 12 if cmd == .Rotate_Right else -math.PI / 12) {
			v.status = "Select units, vehicles or objects with valid positions."
		}
	}
}

rotate_formation :: proc(m: ^Mission_Map, ids: []int, angle: f64) -> bool {
	if len(ids) == 0 {return false}
	pivot: [3]f64
	for i in ids {
		p := m.points[i]
		if p.kind != "Object" || p.id < 0 {return false}
		pivot += p.position
	}
	pivot /= f64(len(ids))
	edits := make([]history.Transform, len(ids))
	defer delete(edits)
	s, c := math.sin(angle), math.cos(angle)
	for i, j in ids {
		p := m.points[i]
		d := p.position - pivot
		next := p
		next.position.x = pivot.x + d.x * c + d.z * s
		next.position.z = pivot.z + d.z * c - d.x * s
		if abs(next.position.x) > 1e8 || abs(next.position.z) > 1e8 {return false}
		if len(ids) > 1 {
			old, first := on_ground(p.position.x, p.position.z)
			height, last := on_ground(next.position.x, next.position.z)
			if first && last {next.position.y += height - old}
		}
		next.yaw_delta += angle
		edits[j] = {i, p, next}
	}
	history.remember_batch(&m.history, edits)
	for edit in edits {m.points[edit.index] = edit.after}
	refresh_bounds(m)
	return true
}

heading_path :: "PositionInfo/angles[1]"
entity_heading :: proc(m: ^Mission_Map, p: mission.Entity) -> f64 {
	heading := p.angles.y
	for edit in m.edits {
		if edit.id == p.id &&
		   edit.path == heading_path {heading, _ = mission.number(edit.value); break}
	}
	a := heading + p.yaw_delta
	return a - math.floor(a / (2 * math.PI)) * (2 * math.PI)
}

// Consume the serialized document and preserve pitch, bank and other fields.
export_rotations :: proc(m: ^Mission_Map, source: string) -> (string, bool) {
	out := source
	for p in m.points {
		if p.yaw_delta == 0 {continue}
		next, ok := scene.set_attribute(
			out,
			p.id,
			heading_path,
			fmt.tprintf("%.10f", entity_heading(m, p)),
		)
		delete(out)
		if !ok {return "", false}
		out = next
	}
	return out, true
}

draw_heading :: proc(r: ^sdl.Renderer, m: ^Mission_Map, index, x, y: int) {
	p := m.points[index]
	if p.kind != "Object" {return}
	angle := entity_heading(m, p)
	dir := [2]f32{f32(math.sin(angle)), -f32(math.cos(angle))}
	center := [2]f32{f32(x), f32(y)}
	tip := center + dir * 22
	dialog_color(r, Gold)
	for side in ([2]f32{-1, 1}) {
		wing := center + dir * 15 + [2]f32{-dir.y, dir.x} * side * 4
		sdl.RenderLine(r, tip.x, tip.y, wing.x, wing.y)
	}
}
