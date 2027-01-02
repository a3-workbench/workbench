// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/mission"
import "core:math"
import "core:slice"
import "core:strings"

Placed_Model :: struct {
	entity, slot:     int,
	position, angles: [3]f32,
}

Mission_Bit :: u32(1 << 31)

// Track the scene inputs themselves. Undo, redo, drag and document changes
// can all change geometry without changing the selected camera.
update_placements :: proc(s: ^Scenery, m: ^Mission_Map) {
	if s.worker != nil || !s.started {return}
	n := 0
	for p, i in m.points {
		if p.kind != "Object" {continue}
		slot, found := library.model_slot(&s.data.archive, p.object_type)
		if !found {continue}
		pos := p.position
		a := p.angles
		if len(m.edits) > 0 {
			for edit in m.edits {
				if edit.id != p.id {continue}
				v, ok := mission.number(edit.value)
				if !ok || abs(v) > 1e5 {continue}
				switch edit.path {
				case "PositionInfo/angles[0]":
					a[0] = v
				case "PositionInfo/angles[1]":
					a[1] = v
				case "PositionInfo/angles[2]":
					a[2] = v
				}
			}
		}
		item := Placed_Model {
			i,
			slot,
			{f32(pos.x), f32(pos.y), f32(pos.z)},
			{f32(a.x), f32(a.y), f32(a.z)},
		}
		ship := &s.data.carrier
		if ship.enabled && slot == ship.anchor {
			pose := placement_pose(item)
			for offset, j in ship.offsets {
				item.slot = ship.slots[j]
				item.position =
					pose[3] + pose[0] * offset.x + pose[1] * offset.y + pose[2] * offset.z
				record_placement(s, item, &n)
			}
		} else {record_placement(s, item, &n)}
	}
	if n < len(s.placements) {resize(&s.placements, n); s.ready = false}
}

// Eden PositionInfo angles are radians. Rotate around the vertical axis,
// then pitch and bank around the resulting local axes.
placement_pose :: proc(item: Placed_Model) -> Placement {
	a := item.angles
	s, c := math.sin(a.y), math.cos(a.y)
	sp, cp := math.sin(a.x), math.cos(a.x)
	sb, cb := math.sin(a.z), math.cos(a.z)
	right := [3]f32{c, 0, -s}
	up := [3]f32{s * sp, cp, c * sp}
	forward := [3]f32{s * cp, -sp, c * cp}
	return {right * cb + up * sb, up * cb - right * sb, forward, item.position}
}

// Keep both resolutions cached. During a camera move draw the resident
// mesh while the requested LOD streams in, without queuing both on a miss.
placed_shape :: proc(s: ^Scenery, item: Placed_Model, depth: f32, budget: int) -> (^Shape, bool) {
	paths := s.data.archive.paths
	if item.slot < 0 || item.slot >= len(paths) {return nil, false}
	base := len(s.data.world.models) * World_LODs + len(catalogue) + item.slot
	if base + len(paths) >= len(s.cache) {return nil, false}
	compact := depth > 80 && s.camera.section != Mission_Bit | u32(item.entity)
	for pass in 0 ..< 2 {
		low := compact if pass == 0 else !compact
		slot := base + (len(paths) if low else 0)
		candidate := load_shape(s, slot, paths[item.slot], low)
		if candidate != nil && len(candidate.geometry.faces) <= budget {return candidate, low}
		if pass == 0 && candidate == nil && !s.cache[slot].attempted {
			other := base + (0 if low else len(paths))
			if s.cache[other].bytes == 0 {break}
		}
	}
	return nil, false
}

draw_placements :: proc(s: ^Scenery, c: ^Relief_Camera) {
	budget := 250000
	visible := make([]Visible_Object, len(s.placements), context.temp_allocator)
	n := 0
	for item, i in s.placements {
		if !visible_sphere(c, item.position, 35) {continue}
		visible[n] = {i32(i), camera_point(c, item.position).z}
		n += 1
	}
	slice.sort_by(visible[:n], nearer)
	for entry in visible[:n] {
		if budget <= 0 || s.canvas.remaining < 0 {break}
		item := s.placements[entry.index]
		shape, compact := placed_shape(s, item, entry.priority, budget)
		if shape == nil {continue}
		budget -= len(shape.geometry.faces)
		pose := placement_pose(item)
		id := Mission_Bit | u32(item.entity)
		if shape.body {
			pose[3] -= pose[1] * shape.foot
		} else if shape.foot < -0.01 {
			h, ok := on_ground(f64(item.position.x), f64(item.position.z))
			if ok {pose[3].y = ground_contact(item.position.y, f32(h), shape.foot)}
		}
		render_shape(s, c, shape, pose, id)
		if shape.body {
			// Use the installed generic face until mission identity resolution is available.
			head := load_shape(
				s,
				len(s.data.world.models) * World_LODs + int(compact),
				"a3/characters_f/heads/m_white_01.p3d",
				compact,
			)
			if head != nil && len(head.geometry.faces) <= budget {
				budget -= len(head.geometry.faces)
				render_shape(s, c, head, pose, id)
			}
		}
	}
}

screen_object :: proc(a: Region) -> u32 {
	s := &scenery
	if !s.ready ||
	   !inside(a) ||
	   s.camera != desk.camera ||
	   s.camera.distance > scene_cutoff() ||
	   a.w != s.canvas.width ||
	   a.h != s.canvas.height {return 0}
	if s.gpu.active {id, _ := gpu_pick(s, &s.gpu.camera, desk.x - a.x, desk.y - a.y); return id}
	return s.canvas.ids[(desk.y - a.y) * a.w + desk.x - a.x]
}

// Some aircraft and trucks use a model origin above the landing gear.
// Keep explicit airborne and buried placements at their saved altitude.
ground_vehicle :: proc(path: string) -> bool {
	for prefix in ([3]string{"a3/air_", "a3/soft_", "a3/armor_"}) {
		if strings.has_prefix(path, prefix) {return true}
	}
	return false
}

ground_contact :: proc(y, terrain_height, foot: f32) -> f32 {
	if abs(y - terrain_height) > 0.2 {return y}
	return max(y, terrain_height - foot)
}
