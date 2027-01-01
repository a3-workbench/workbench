// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/terrain"
import "core:slice"
import "core:strings"

Visible_Object :: struct {
	index:    i32,
	priority: f32,
}

nearer :: proc(a, b: Visible_Object) -> bool {
	if a.priority == b.priority {return a.index < b.index}
	return a.priority < b.priority
}

visible_objects :: proc(s: ^Scenery, c: ^Relief_Camera) -> []Visible_Object {
	center := s.camera.center
	x, z := f32(center.x), f32(center.y)
	radius := f32(scene_cutoff())
	eye := [2]f32{f32(c.eye.x), f32(c.eye.y)}
	near := terrain.nearby(s.data.index, eye.x, eye.y, radius)
	found := make([]Visible_Object, len(near), context.temp_allocator)
	n := 0
	for index in near {
		item := &s.data.world.objects[index]
		p := item.position
		dist := (p.x - x) * (p.x - x) + (p.z - z) * (p.z - z)
		dx, dy, dz := p.x - eye.x, p.y - f32(c.altitude), p.z - eye.y
		if dx * dx + dy * dy + dz * dz > radius * radius || !visible_sphere(c, p, 70) {continue}
		found[n] = {index, dist}
		n += 1
	}
	slice.sort_by(found[:n], nearer)
	return found[:n]
}

draw_world :: proc(s: ^Scenery, c: ^Relief_Camera) {
	limits := [3]int{380000, 900000, 120000}
	near := [3]f32{90, 185, 0}
	pixels := [3]f32{1.5, 0.9, 3.5}
	limit := limits[desk.prefs.detail]
	for entry in visible_objects(s, c) {
		if s.canvas.remaining < 0 || s.faces >= limit {break}
		obj := &s.data.world.objects[entry.index]
		model := int(obj.model)
		path := s.data.world.models[model]
		distance := camera_point(c, obj.position).z
		lod_range := near[desk.prefs.detail]
		// Tree atlases contain only a handful of intersecting billboards.
		// Switch to a geometric crown before individual branches are visible.
		if distance < 220 && strings.contains(path, "\\tree\\") {
			lod_range = min(220, lod_range * 1.35)
		}
		finer := 1 if distance < lod_range && lod_range > 0 else 0
		shape := load_shape(s, model * 2 + finer, path)
		if shape == nil && finer != 0 {shape = load_shape(s, model * 2, path)}
		if shape == nil {continue}
		if shape.radius * f32(c.focal) < distance * pixels[desk.prefs.detail] ||
		   !visible_sphere(c, obj.position, shape.radius * 1.5) {continue}
		if len(shape.geometry.faces) > limit - s.faces {continue}
		pose := terrain.pose(obj)
		if !sensible_basis(pose) {continue}
		render_shape(s, c, shape, pose, u32(entry.index) + 1)
	}
}

sensible_basis :: proc(pose: Placement) -> bool {
	for i in 0 ..< 3 {
		axis := pose[i]
		size := axis.x * axis.x + axis.y * axis.y + axis.z * axis.z
		if !(size >= 0.0001 && size <= 400) {return false}
	}
	return true
}

render_shape :: proc(s: ^Scenery, c: ^Relief_Camera, shape: ^Shape, pose: Placement, id: u32) {
	m := &shape.geometry
	if len(s.scratch) < len(m.vertices) {
		delete(s.scratch)
		s.scratch = make([]Projected, len(m.vertices))
	}
	draw_geometry(&s.canvas, c, m, pose, s.scratch, id, shape.color, shape)
	cast_shadow(&s.sun, shape, pose[3], s.scratch, id)
	s.drawn += 1
	s.faces += len(m.faces)
}
