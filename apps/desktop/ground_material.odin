// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/paa"
import "../../core/raster"
import "../../core/terrain"
import "core:math"

// At most twenty distinct diffuse maps in the four active terrain tiles.
// Masks and virtual paths are owned by the surface window. No path from
// a material is ever passed to the host file system.
Ground_Materials :: struct {
	key:      [2]int,
	side:     int,
	count:    int,
	textures: [20][3]raster.Material,
	ids:      [4][5]int,
}

destroy_ground_materials :: proc(m: ^Ground_Materials) {
	for levels in m.textures[:m.count] {
		for texture in levels {delete(texture.image.pixels)}
	}
	m^ = {}
}

prepare_ground_materials :: proc(s: ^Scenery, c: ^Relief_Camera) -> bool {
	w := &s.cover.window
	if !w.valid || c.radius > 150 {return false}
	return load_ground_materials(&s.ground_materials, w, &s.data.archive, desk.prefs.texture, 3)
}

load_ground_materials :: proc(
	m: ^Ground_Materials,
	w: ^terrain.Surface_Window,
	archive: ^library.Index,
	quality, levels_needed: int,
) -> bool {
	sizes := [3]int{256, 512, 128}
	side := sizes[quality]
	if m.side == side && m.key == w.key {return m.count > 0}
	destroy_ground_materials(m)
	m.key = w.key
	m.side = side
	paths: [20]string
	for tile, i in w.tiles {
		for path, j in tile.textures {
			if path == "" {continue}
			id := m.count
			for prior, k in paths[:m.count] {
				if path == prior {id = k; break}
			}
			if id == m.count {
				image, ok := library.read_texture(archive, path, side)
				if !ok {continue}
				paths[id] = path
				m.count += 1
				levels := &m.textures[id]
				for &level, l in levels[:levels_needed] {
					if l > 0 {
						image, ok = library.read_texture(archive, path, side >> uint(l))
						if !ok {break}
					}
					level = {
						image      = image,
						linear     = true,
						brightness = 1.16,
					}
				}
			}
			m.ids[i][j] = id + 1
		}
	}
	return m.count > 0
}

// Bilinear mask sampling softens material boundaries without bleeding
// adjacent atlas tiles. The fifth surface uses inverse alpha.
ground_weights :: proc(img: paa.Image, uv: [2]f64) -> [5]f32 {
	u := clamp(f32(uv.x) * f32(img.width) - 0.5, 0, f32(img.width - 1))
	v := clamp(f32(uv.y) * f32(img.height) - 0.5, 0, f32(img.height - 1))
	x, y := int(u), int(v)
	next := min(img.width - 1, x + 1)
	a, b := 4 * (y * img.width + x), 4 * (y * img.width + next)
	row := min(img.height - 1, y + 1)
	c, d := 4 * (row * img.width + x), 4 * (row * img.width + next)
	fx, fy := u - f32(x), v - f32(y)
	rgba: [4]f32
	p := img.pixels
	for &value, i in rgba {
		top := f32(p[a + i]) * (1 - fx) + f32(p[b + i]) * fx
		bottom := f32(p[c + i]) * (1 - fx) + f32(p[d + i]) * fx
		value = (top * (1 - fy) + bottom * fy) / 255
	}
	r, g, bv, alpha := rgba.r, rgba.g, rgba.b, rgba.a
	return {max(0, 1 - r - g - bv) * alpha, r * alpha, g * alpha, bv * alpha, 1 - alpha}
}

ground_colour :: proc(
	m: ^Ground_Materials,
	w: ^terrain.Surface_Window,
	pos: [2]f64,
	level: int,
) -> (
	[3]f32,
	f32,
) {
	id, uv := terrain.surface_uv(w, pos)
	if id < 0 {return {}, 0}
	img := w.tiles[id].mask
	if img.width == 0 {return {}, 0}
	weights := ground_weights(img, uv)
	// Repeat in world metres, independent of the moving satellite patch.
	coord := raster.UV{f32(pos.x * 0.1), f32(-pos.y * 0.1)}
	colour: [3]f32
	total := f32(0)
	for weight, i in weights {
		slot := m.ids[id][i]
		if slot == 0 || weight < 0.02 {continue}
		lod := level
		levels := &m.textures[slot - 1]
		for lod > 0 && levels[lod].image.width == 0 {lod -= 1}
		p := raster.sample(&levels[lod], coord)
		if p.a == 0 {continue}
		colour += [3]f32{f32(p.r), f32(p.g), f32(p.b)} * weight
		total += weight
	}
	if total == 0 {return {}, 0}
	return colour / total, min(1, total)
}

paint_materials :: proc(s: ^Scenery, c: ^Relief_Camera, first, end: int) {
	f := &s.canvas
	m := &s.ground_materials
	w := &s.cover.window
	for y in first ..< end {
		down := (f64(y) + 0.5 - c.half_h) / c.focal
		step := c.forward * (c.cosine - down * c.sine)
		for x in 0 ..< f.width {
			i := y * f.width + x
			if f.depth[i] <= 1.0 / 100 {continue}
			depth := 1 / f64(f.depth[i])
			altitude := c.altitude - depth * (c.sine + down * c.cosine)
			if !underwater_view && altitude <= 0.05 {continue}
			horizontal := (f64(x) + 0.5 - c.half_w) / c.focal
			pos := c.eye + (step + c.right * horizontal) * depth
			footprint := depth * f64(m.side) / (10 * c.focal)
			lod := 0 if footprint < 1.6 else (1 if footprint < 3.2 else 2)
			colour, weight := ground_colour(m, w, pos, lod)
			if weight == 0 {continue}
			blend := weight * f32(clamp((100 - depth) / 65, 0, 1))
			p := &f.pixels[i]
			if p.a == 0 {
				p^ = {u8(colour.r), u8(colour.g), u8(colour.b), u8(255 * blend)}
				continue
			}
			blend *= 0.84
			for ch in 0 ..< 3 {p[ch] = u8(math.round(f32(p[ch]) * (1 - blend) + colour[ch] * blend))}
		}
	}
}
