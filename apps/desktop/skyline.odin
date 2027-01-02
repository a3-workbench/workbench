// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/terrain"
import "core:strings"

// A separate WRP index keeps distant structures in the frame even when a
// nearby forest or detailed street has consumed the local triangle budget.
skyline_index :: proc(world: ^terrain.World) -> terrain.Spatial {
	mask := make([]bool, len(world.models))
	defer delete(mask)
	for path, i in world.models {
		mask[i] = building_detail(path, 0, 1)
		if mask[i] {continue}
		for kind in ([?]string{"bridge", "castle", "windmill", "windturbine", "lighthouse", "mast_", "radar", "silo", "crane", "stadium", "pier_", "powerplant", "chimney", "apartment", "skyscraper"}) {
			if strings.contains(path, kind) {mask[i] = true; break}
		}
	}
	return terrain.build_index(world.objects, mask)
}

local_range :: proc(s: ^Scenery) -> f32 {
	radius := f32(scene_cutoff())
	if !s.gpu_batch.collecting || radius <= 2500 {return min(radius, 2500)}
	return min(radius, 1200)
}

draw_skyline :: proc(s: ^Scenery, c: ^Relief_Camera) {
	if !s.gpu_batch.collecting {return}
	inner, outer := local_range(s), f32(scene_cutoff())
	if outer <= inner {return}
	eye := [3]f32{f32(c.eye.x), f32(c.altitude), f32(c.eye.y)}
	budgets := [3]int{185000, 380000, 80000}
	// Allocate separate bands so nearby buildings cannot hide the entire horizon.
	budget := [3]int{0, 0, 0}
	for &b in budget {b = budgets[desk.prefs.detail] / 3}
	for i in terrain.nearby(s.data.skyline, eye.x, eye.z, outer) {
		obj := &s.data.world.objects[i]
		delta := obj.position - eye
		d2 := gpu_dot(delta, delta)
		if d2 <= inner * inner || d2 > outer * outer {continue}
		band := clamp(int((d2 - inner * inner) * 3 / (outer * outer - inner * inner)), 0, 2)
		if budget[band] <= 0 || !visible_sphere(c, obj.position, 100) {continue}
		model := int(obj.model)
		shape := load_shape(s, model * World_LODs, s.data.world.models[model])
		if shape == nil || len(shape.geometry.faces) > budget[band] {continue}
		depth := camera_point(c, obj.position).z
		if shape.radius * f32(c.focal) < depth * 0.9 ||
		   !visible_sphere(c, obj.position, shape.radius * 1.5) {continue}
		pose := terrain.pose(obj)
		if !sensible_basis(pose) {continue}
		budget[band] -= len(shape.geometry.faces)
		render_shape(s, c, shape, pose, u32(i) + 1)
	}
}
