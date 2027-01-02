// SPDX-License-Identifier: MPL-2.0
package main

import "core:strings"
import sdl "vendor:sdl3"

Placement_Lens :: struct {
	id:      u32,
	ceiling: f32,
	uniform: [4]f32,
}

prepare_lighting :: proc(v: ^Preview, a: Region) {
	s := &scenery
	lighting := daylight(v.scene.env)
	lens := placement_lens(v, a)
	if lens != s.gpu.lens || s.gpu.light != lighting {
		s.gpu.light = lighting
		s.gpu.lens = lens
		s.ready = false
	}
}

placement_lens :: proc(v: ^Preview, a: Region) -> Placement_Lens {
	s := &scenery
	previous := s.camera
	previous.section, previous.ceiling = desk.camera.section, desk.camera.ceiling
	if !inside(a) ||
	   desk.placing <= 0 ||
	   desk.camera.section != 0 ||
	   !s.gpu.active ||
	   previous != desk.camera ||
	   desk.previewing ||
	   sdl.GetModState() & (sdl.KMOD_ALT | sdl.KMOD_SHIFT) != {} {return {}}
	if prop_at(desk.placing - 1).icon_id != .Character {return {}}
	// Inspect the uncut roof when following the pointer across room boundaries.
	batch := &s.gpu_batch
	prev := batch.section
	batch.section = 0
	batch.pick.valid = false
	id, _ := gpu_pick(s, &s.gpu.camera, desk.x - a.x, desk.y - a.y)
	batch.section = prev
	batch.pick.valid = false
	pos: [3]f32
	if id & Mission_Bit != 0 {
		i := int(id &~ Mission_Bit)
		if i >= len(v.scene.points) ||
		   !strings.has_prefix(v.scene.points[i].object_type, "Land_") {return {}}
		p := v.scene.points[i].position
		pos = {f32(p.x), f32(p.y), f32(p.z)}
	} else {
		if id == 0 || int(id) > len(s.data.world.objects) {return {}}
		obj := s.data.world.objects[id - 1]
		if !building_detail(s.data.world.models[obj.model], 0, 1) {return {}}
		pos = obj.position
	}
	h, ok := on_ground(f64(pos.x), f64(pos.z))
	if !ok {return {}}
	if id & Mission_Bit != 0 {h = max(h, f64(pos.y))}
	return {
		id,
		f32(h) + 2.25,
		{0, f32(desk.x - a.x - a.w / 2), f32(a.h / 2 - desk.y), clamp(f32(a.h) * 0.18, 60, 185)},
	}
}
