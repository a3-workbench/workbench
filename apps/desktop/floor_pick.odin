// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:strings"
import sdl "vendor:sdl3"

// Invert the raster projection at the pixel centre. Reciprocal depth comes
// from the same camera as the object ID, including near-plane clipping.
floor_sample :: proc(f: ^raster.Frame, c: ^Relief_Camera, x, y: int, id: u32) -> ([3]f64, bool) {
	if x < 0 || y < 0 || x >= f.width || y >= f.height {return {}, false}
	hit: u32
	inverse: f32
	if f == &scenery.canvas && scenery.gpu.active {
		hit, inverse = gpu_pick(&scenery, c, x, y)
	} else {
		i := y * f.width + x
		hit, inverse = f.ids[i], f.depth[i]
	}
	if hit != id || !(inverse > 0 && inverse <= 1.00001) {return {}, false}
	depth := 1 / f64(inverse)
	right := (f64(x) + 0.5 - c.half_w) / c.focal
	down := (f64(y) + 0.5 - c.half_h) / c.focal
	step := c.right * right + c.forward * (c.cosine - down * c.sine)
	p := c.eye + depth * step
	return {p.x, c.altitude - depth * (c.sine + down * c.cosine), p.y}, true
}

// The horizontal and vertical pixel tangents must describe the same visible
// face. Reject wall edges and discontinuities between storeys on one object.
floor_plane :: proc(
	f: ^raster.Frame,
	c: ^Relief_Camera,
	x, y: int,
	id: u32,
) -> (
	point, normal: [3]f64,
	ok: bool,
) {
	if id == 0 {return}
	valid: bool
	point, valid = floor_sample(f, c, x, y, id)
	if !valid {return}
	left, l := floor_sample(f, c, x - 1, y, id)
	right, r := floor_sample(f, c, x + 1, y, id)
	top, t := floor_sample(f, c, x, y - 1, id)
	bottom, b := floor_sample(f, c, x, y + 1, id)
	if !l || !r || !t || !b {return}
	u, v := right - left, bottom - top
	normal = {u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x}
	// World axes are east, elevation, north. A floor facing the camera
	// has a positive Y component. Limit the slope to about 22 degrees.
	if !(normal.y > 1e-12 &&
		   normal.x * normal.x + normal.z * normal.z <= 0.16 * normal.y * normal.y) {return}
	normal /= normal.y
	for p in ([4][3]f64{left, right, top, bottom}) {
		d := p - point
		if abs(d.x * normal.x + d.y + d.z * normal.z) > 0.015 {return}
	}
	return point, normal, true
}

// A grid snap must stay on the same visible floor. A target beyond an
// edge or behind a wall cannot be verified from this view.
floor_contact :: proc(
	f: ^raster.Frame,
	c: ^Relief_Camera,
	x, y: int,
	id: u32,
	snap: bool,
) -> (
	[3]f64,
	bool,
) {
	p, n, ok := floor_plane(f, c, x, y, id)
	if !ok {return {}, false}
	if !snap {return p, true}
	east, north := snap_position(p.x), snap_position(p.z)
	height := p.y - (east - p.x) * n.x - (north - p.z) * n.z
	target := [3]f64{east, height, north}
	q := camera_point(c, {f32(east), f32(height), f32(north)})
	if q.z < 1 {return {}, false}
	px, py := int(c.half_w + f64(q.x / q.z)), int(c.half_h + f64(q.y / q.z))
	sample, _, valid := floor_plane(f, c, px, py, id)
	d := sample - target
	if !valid || abs(d.x * n.x + d.y + d.z * n.z) > 0.025 {return {}, false}
	return target, true
}

floor_pick :: proc(
	m: ^Mission_Map,
	a: Region,
	ignore := -1,
) -> (
	point: [3]f64,
	building, valid: bool,
) {
	id := screen_object(a)
	if id == 0 || sdl.GetModState() & sdl.KMOD_SHIFT != {} {return}
	if id & Mission_Bit != 0 {
		i := int(id &~ Mission_Bit)
		if i == ignore ||
		   i >= len(m.points) ||
		   !strings.has_prefix(m.points[i].object_type, "Land_") {return}
	} else {
		if int(id) > len(scenery.data.world.objects) {return}
		o := scenery.data.world.objects[id - 1]
		path := scenery.data.world.models[o.model]
		if !building_detail(path, 0, 1) &&
		   !strings.contains(path, "structures") &&
		   !strings.contains(path, "bridge") {return}
	}
	building = true
	cam := desk.camera
	c, ok := relief_camera(a, active_heights(), cam.center, cam.distance, cam.yaw, cam.pitch)
	if !ok {return}
	point, valid = floor_contact(&scenery.canvas, &c, desk.x - a.x, desk.y - a.y, id, desk.snap)
	return
}

// Object positions in PositionInfo are absolute. Markers and triggers
// continue to use the draped terrain projection.
entity_pixel :: proc(a: Region, position: [3]f64, object: bool) -> (int, int, bool) {
	cam := desk.camera
	heights := active_heights()
	if !object {return relief_project(a, heights, cam.center, cam.distance, cam.yaw, cam.pitch, {position.x, position.z})}
	c, valid := relief_camera(a, heights, cam.center, cam.distance, cam.yaw, cam.pitch)
	if !valid || !(abs(position.y) <= 1e8) {return 0, 0, false}
	q := camera_point(&c, {f32(position.x), f32(position.y), f32(position.z)})
	if q.z < 1 {return 0, 0, false}
	dx, dy := f64(q.x / q.z), f64(q.y / q.z)
	if abs(dx) >= c.half_w || abs(dy) >= c.half_h {return 0, 0, false}
	return int(c.mid_x + dx), int(c.mid_y + dy), true
}
