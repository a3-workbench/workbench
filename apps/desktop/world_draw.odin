// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/terrain"
import "core:math"
import "core:slice"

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
		p := item.transform[3]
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
		pose := obj.transform
		if !sensible_basis(pose) {continue}
		finer := 0
		if camera_point(c, pose[3]).z < near[desk.prefs.detail] {finer = 1}
		shape := load_shape(s, model * 2 + finer, s.data.world.models[model])
		if shape == nil {continue}
		distance := camera_point(c, pose[3]).z
		if shape.radius * f32(c.focal) < distance * pixels[desk.prefs.detail] ||
		   !visible_sphere(c, pose[3], shape.radius * 1.5) {continue}
		if len(shape.geometry.faces) > limit - s.faces {continue}
		render_shape(s, c, shape, pose, u32(entry.index) + 1)
	}
}

sensible_basis :: proc(pose: Placement) -> bool {
	for i in 0 ..< 3 {
		axis := pose[i]
		size := math.sqrt(axis.x * axis.x + axis.y * axis.y + axis.z * axis.z)
		if !(size >= 0.01 && size <= 20) {return false}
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
	cast_shadow(&s.sun, shape, pose[3], s.scratch)
	s.drawn += 1
	s.faces += len(m.faces)
}
