// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/terrain"
import "core:slice"
import "core:strings"

World_LODs :: 3

// Distant building meshes often close windows and omit floors, stairs and rooms.
// Keep the full visual mesh near the camera, independent of centre-of-orbit distance.
building_detail :: proc(path: string, depth, near: f32) -> bool {
	if near <= 0 || depth > near * 0.5 {return false}
	for part in ([?]string{"airport", "house", "building", "barrack", "hangar", "shed", "tower", "garage", "factory", "hospital", "shop", "office", "church"}) {
		if strings.contains(path, part) {return true}
	}
	return false
}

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
	radius := local_range(s)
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
	if s.gpu_batch.collecting {limit += s.faces}
	// Reserve half the triangle budget for buildings and distant silhouettes.
	crown_budget := limit / 2
	for entry in visible_objects(s, c) {
		if s.canvas.remaining < 0 || s.faces >= limit {break}
		obj := &s.data.world.objects[entry.index]
		model := int(obj.model)
		path := s.data.world.models[model]
		if s.gpu_batch.collecting &&
		   model < len(s.data.roads.airfield.models) &&
		   s.data.roads.airfield.models[model] {continue}
		distance := camera_point(c, obj.position).z
		lod_range := near[desk.prefs.detail]
		// Tree atlases contain only a handful of intersecting billboards.
		// Switch to a geometric crown before individual branches are visible.
		tree := distance < 320 && tree_model(path)
		if tree {
			lod_range = min(320, lod_range * 2.5)
		}
		finer := 1 if distance < lod_range && lod_range > 0 else 0
		if building_detail(path, distance, lod_range) ||
		   (distance < 220 && strings.contains(path, "airport")) ||
		   (lod_range > 0 && distance < lod_range && strings.contains(path, "rocks_")) {finer = 2}
		if s.camera.section == u32(entry.index) + 1 ||
		   s.gpu.lens.id == u32(entry.index) + 1 {finer = 2}
		shape: ^Shape
		for tier := finer; tier >= 0; tier -= 1 {
			if tree && tier > 0 && crown_budget <= 0 {continue}
			candidate := load_shape(s, model * World_LODs + tier, path)
			if candidate != nil && len(candidate.geometry.faces) <= limit - s.faces {
				if tree && tier > 0 && len(candidate.geometry.faces) > crown_budget {
					continue
				}
				finer = tier
				shape = candidate
				break
			}
		}
		if shape == nil {continue}
		if shape.radius * f32(c.focal) < distance * pixels[desk.prefs.detail] ||
		   !visible_sphere(c, obj.position, shape.radius * 1.5) {continue}
		pose := terrain.pose(obj)
		if !sensible_basis(pose) {continue}
		if tree && finer > 0 {crown_budget -= len(shape.geometry.faces)}
		render_shape(s, c, shape, pose, u32(entry.index) + 1)
	}
	draw_skyline(s, c)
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
	if s.gpu_batch.collecting {
		gpu_instance(&s.gpu_batch, shape, pose, id)
		s.drawn += 1
		s.faces += len(shape.geometry.faces)
		return
	}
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
