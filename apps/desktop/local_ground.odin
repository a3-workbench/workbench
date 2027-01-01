// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/paa"
import "../../core/raster"
import "../../core/terrain"
import sdl "vendor:sdl3"

Patch :: struct {
	source:  terrain.Detail,
	image:   paa.Image,
	origin:  [2]f64,
	key:     [2]int,
	loaded:  bool,
	texture: ^sdl.Texture,
}

release_patch :: proc(p: ^Patch) {
	terrain.destroy_detail(&p.source)
	delete(p.image.pixels)
	if p.texture != nil {sdl.DestroyTexture(p.texture)}
	p^ = {}
}

prepare_patch :: proc(p: ^Patch, root: string, center: [2]f64) -> bool {
	if root == "" || len(desk.heights) != Relief_Cells * Relief_Cells {return false}
	for axis in center {if !(axis >= 0 && axis <= Relief_Size) {return false}}
	key := [2]int{int(center.x / terrain.CELL + 0.5), int(center.y / terrain.CELL + 0.5)}
	if p.loaded && key == p.key {return p.image.width > 0}
	img, origin, ok := terrain.detail_image(&p.source, root, center.x, center.y)
	if p.texture != nil {sdl.DestroyTexture(p.texture); p.texture = nil}
	delete(p.image.pixels)
	p.image, p.origin, p.key, p.loaded = img, origin, key, true
	if !ok {return false}
	tone_patch(img, origin, desk.heights)
	return true
}

tone_patch :: proc(img: paa.Image, origin: [2]f64, heights: []f32) {
	table: [256]u8
	for &tone, i in table {tone = u8(min(255, f64(i) * 1.24 + 7))}
	for y in 0 ..< img.height {
		v := clamp((origin.y + f64(img.height - y) - 0.5) / 7.5, 0, 4095)
		row := min(4094, int(v))
		fy := f32(v - f64(row))
		for x in 0 ..< img.width {
			index := 4 * (y * img.width + x)
			u := clamp((origin.x + f64(x) + 0.5) / 7.5, 0, 4095)
			col := min(4094, int(u))
			fx := f32(u - f64(col))
			at := row * 4096 + col
			lower := heights[at] * (1 - fx) + heights[at + 1] * fx
			upper := heights[at + 4096] * (1 - fx) + heights[at + 4097] * fx
			h := lower * (1 - fy) + upper * fy
			if h < 0 {
				depth := int(min(-h * 2, 80))
				img.pixels[index] = u8(53 - depth / 3)
				img.pixels[index + 1] = u8(127 - depth)
				img.pixels[index + 2] = u8(141 - depth)
			} else {
				for k in 0 ..< 3 {img.pixels[index + k] = table[img.pixels[index + k]]}
			}
		}
	}
}

detail_map :: proc(r: ^sdl.Renderer, a: Region, center: [2]f64, scale: f64) {
	p := &scenery.plan
	if scale < 0.6 || !prepare_patch(p, scenery.root, center) {return}
	size := i32(p.image.width)
	if p.texture == nil {
		p.texture = sdl.CreateTexture(r, .RGBA32, .STATIC, size, size)
		if p.texture == nil {return}
		if !sdl.UpdateTexture(p.texture, nil, raw_data(p.image.pixels), size * 4) {
			sdl.DestroyTexture(p.texture)
			p.texture = nil
			return
		}
	}
	sdl.SetTextureScaleMode(p.texture, .NEAREST if desk.prefs.filter == 1 else .LINEAR)
	origin := [2]f64 {
		f64(a.x + a.w / 2) + (p.origin.x - center.x) * scale,
		f64(a.y + a.h / 2) + (center.y - p.origin.y - f64(size)) * scale,
	}
	src, dest, ok := map_crop(a, origin, f64(size), scale)
	if ok {sdl.RenderTexture(r, p.texture, &src, &dest)}
}

detail_surface :: proc(s: ^Scenery, c: ^Relief_Camera) {
	p := &s.patch
	if !prepare_patch(p, s.root, s.camera.center) {return}
	world_rows(s, c, paint_rows)
}

paint_rows :: proc(s: ^Scenery, c: ^Relief_Camera, first, end: int) {
	p := &s.patch
	raster.paint_ground(
		&s.canvas,
		p.image,
		{f32(p.origin.x), f32(p.origin.y)},
		{f32(c.eye.x), f32(c.eye.y)},
		{f32(c.forward.x), f32(c.forward.y)},
		{f32(c.right.x), f32(c.right.y)},
		f32(c.focal),
		f32(c.sine),
		f32(c.cosine),
		first,
		end,
	)
}
