// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:math"

Sun_Map :: struct {
	frame:    raster.Frame,
	scratch:  []raster.Point,
	origin:   [2]f32,
	scale:    f32,
	active:   bool,
	reusable: bool,
	settings: Preferences,
	// A fixed-size tag table for static scenery only. Collisions cause a
	// harmless redraw; the full instance ID must match to skip a caster.
	casters:  [8192]u32,
}

// An orthographic projection along the sun direction used by raster.lighting.
// Height along each light ray determines the first surface facing the sun.
sun_plane :: proc(p: raster.Point) -> [2]f32 {
	return {p.x + p.y * (0.52 / 0.76), p.z - p.y * (0.39 / 0.76)}
}

begin_sun :: proc(s: ^Sun_Map, c: Orbit) {
	s.active = false
	if desk.prefs.shadows == 2 || c.distance > 650 {return}
	resolution := 1280 if desk.prefs.shadows == 1 else 768
	altitude, _ := relief_sample(active_heights(), c.center, active_grid())
	center := sun_plane({f32(c.center.x), f32(altitude), f32(c.center.y)})
	scale := f32(resolution) / clamp(f32(c.distance) * 2, 80, 760)
	// A static object's shadow is invariant under camera orbit. Keep the
	// snapped projection until its texels, lighting or placement inputs change.
	origin: [2]f32
	for value, i in center {origin[i] = math.floor(value * scale) - f32(resolution / 2)}
	if !s.reusable || origin != s.origin || scale != s.scale || s.settings != desk.prefs {
		if !raster.begin(&s.frame, resolution, resolution) {return}
		s.casters = {}
		s.origin, s.scale, s.settings = origin, scale, desk.prefs
		s.reusable = true
	} else {s.frame.remaining = 16_000_000}
	s.active = true
}

cast_shadow :: proc(
	s: ^Sun_Map,
	shape: ^Shape,
	origin: raster.Point,
	verts: []Projected,
	id: u32,
) {
	if !s.active || s.frame.remaining < 0 {return}
	center := sun_plane(origin) * s.scale - s.origin
	border := shape.radius * 2 * s.scale
	for p in center {if p < -border || p > f32(s.frame.width) + border {return}}
	if id & Mission_Bit != 0 {
		// A placed object can move or disappear between frames.
		s.reusable = false
	} else {
		slot := id % len(s.casters)
		if s.casters[slot] == id {return}
		s.casters[slot] = id
	}
	n := len(shape.geometry.vertices)
	if len(s.scratch) < n {
		delete(s.scratch)
		s.scratch = make([]raster.Point, n)
	}
	for &p, i in s.scratch[:n] {
		world := verts[i].local + origin
		q := sun_plane(world) * s.scale - s.origin
		p = {q.x, q.y, world.y + 1024}
	}
	for face, i in shape.geometry.faces {
		if s.frame.remaining < 0 {return}
		a, b, c := s.scratch[face[0]], s.scratch[face[1]], s.scratch[face[2]]
		if !covers_pixel(a, b, c, s.frame.width, s.frame.height) {continue}
		// Alpha-tested foliage casts a silhouette instead of its billboard.
		if i < len(shape.materials.faces) {
			texture := shape.materials.faces[i]
			if texture >= 0 && texture < len(shape.textures) && shape.cutouts[texture] {
				uv := shape.materials.uv
				mat := raster.Material {
					image      = shape.textures[texture],
					uv         = {uv[face[0]], uv[face[1]], uv[face[2]]},
					brightness = 1,
				}
				raster.triangle(&s.frame, a, b, c, 1, {}, &mat)
				continue
			}
		}
		raster.triangle(&s.frame, a, b, c, 1, {})
	}
}

sun_occlusion :: proc(s: ^Sun_Map, world: raster.Point) -> f32 {
	uv := sun_plane(world) * s.scale - s.origin - [2]f32{0.5, 0.5}
	x, y := int(uv.x), int(uv.y)
	w := s.frame.width
	if x < 1 || x >= w - 1 || y < 1 || y >= w - 1 {return 0}
	dx, dy := uv.x - f32(x), uv.y - f32(y)
	z := world.y + 1024 + 0.15 + 0.55 / s.scale
	i := y * w + x
	d := s.frame.depth
	weight := f32(0)
	if d[i] > z {weight += (1 - dx) * (1 - dy)}
	if d[i + 1] > z {weight += dx * (1 - dy)}
	if d[i + w] > z {weight += (1 - dx) * dy}
	if d[i + w + 1] > z {weight += dx * dy}
	return weight * min(1, f32(min(x, y, w - x, w - y)) / 24)
}

// Recover world positions from reciprocal depth. Only affect the colour
// buffer, leaving the picking and terrain-intersection data untouched.
atmosphere :: proc(s: ^Scenery, c: ^Relief_Camera, first, end: int) {
	density := [3]f32{0.00042, 0.0011, 0}
	haze := density[desk.prefs.haze]

	f := &s.canvas
	sine, cosine := f32(c.sine), f32(c.cosine)
	right := [2]f32{f32(c.right.x), f32(c.right.y)}
	forward := [2]f32{f32(c.forward.x), f32(c.forward.y)}
	eye := [2]f32{f32(c.eye.x), f32(c.eye.y)}
	focal := f32(c.focal)
	for y in first ..< end {
		down := (f32(y) + 0.5 - f32(c.half_h)) / focal
		base := forward * (cosine - down * sine)
		sky := sky_colour(-sine - down * cosine)
		for x in 0 ..< f.width {
			idx := y * f.width + x
			if f.depth[idx] <= 0 {
				if underwater_view &&
				   c.altitude < 0 {f.pixels[idx] = {28, 81, 96, 255}} else {f.pixels[idx] = sky}
				continue
			}
			depth := 1 / f.depth[idx]
			fog := min(0.68, max(0, depth - 50) * haze)
			p := &f.pixels[idx]
			altitude := f32(c.altitude) - depth * (sine + down * cosine)
			path := f32(0)
			if underwater_view && (altitude < 0 || c.altitude < 0) {
				horizontal := (f32(x) + 0.5 - f32(c.half_w)) / focal
				path = water_path(
					f32(c.altitude),
					altitude,
					depth * math.sqrt(1 + down * down + horizontal * horizontal),
				)
				fog = min(0.68, max(0, depth - path - 50) * haze)

			}
			if p.a == 0 {
				// The distant satellite layer is already on the SDL target.
				p^ = {181, 196, 207, u8(255 * fog)}
				if path > 0 {p.a = 0; water_light(p, path)}
				continue
			}
			shade := f32(0)
			if s.sun.active {
				horizontal := (f32(x) + 0.5 - f32(c.half_w)) / focal
				pos := eye + (base + right * horizontal) * depth
				shade = sun_occlusion(&s.sun, {pos.x, altitude, pos.y})
			}
			occlusion := f32(0)
			if s.sun.active &&
			   desk.prefs.detail != 2 {occlusion = contact_shade(f, x, y, depth, focal)}
			for tint, ch in ([3]f32{202, 215, 224}) {
				value := f32(p[ch]) * (1 - occlusion) * (1 - shade * (0.33 - 0.045 * f32(ch)))
				p[ch] = u8(value * (1 - fog) + fog * tint)
			}
			if path > 0 {water_light(p, path)}
		}
	}
}
