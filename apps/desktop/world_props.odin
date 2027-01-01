// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "core:strings"

Placed_Model :: struct {
	entity, slot: int,
	position:     [3]f32,
}

Mission_Bit :: u32(1 << 31)

// Track the scene inputs themselves. Undo, redo, drag and document changes
// can all change geometry without changing the selected camera.
update_placements :: proc(s: ^Scenery, m: ^Mission_Map) {
	n := 0
	for p, i in m.points {
		if p.kind != "Object" ||
		   len(p.object_type) < 5 ||
		   !strings.equal_fold(p.object_type[:5], "Land_") {continue}
		for prop, slot in catalogue {
			if !strings.equal_fold(prop.class, p.object_type) {continue}
			pos := p.position
			item := Placed_Model{i, slot, {f32(pos.x), f32(pos.y), f32(pos.z)}}
			if n >= len(s.placements) {
				append(&s.placements, item)
				s.ready = false
			} else if s.placements[n] != item {
				s.placements[n] = item
				s.ready = false
			}
			n += 1
			break
		}
	}
	if n < len(s.placements) {resize(&s.placements, n); s.ready = false}
}

draw_placements :: proc(s: ^Scenery, c: ^Relief_Camera) {
	budget := 250000
	for item in s.placements {
		p := item.position
		if !visible_sphere(c, p, 35) {continue}
		path := library.prop_path(catalogue[item.slot].class)
		if path == "" {continue}
		shape := load_shape(s, len(s.data.world.models) * 2 + item.slot, path)
		if shape == nil || len(shape.geometry.faces) > budget {continue}
		budget -= len(shape.geometry.faces)
		pose := Placement{{1, 0, 0}, {0, 1, 0}, {0, 0, 1}, p}
		render_shape(s, c, shape, pose, Mission_Bit | u32(item.entity))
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
	return s.canvas.ids[(desk.y - a.y) * a.w + desk.x - a.x]
}
