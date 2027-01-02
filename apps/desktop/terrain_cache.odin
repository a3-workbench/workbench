// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import sdl "vendor:sdl3"

// Keep the base layer independent of selections and widgets. A fresh depth
// buffer still needs the terrain pass, even when the camera hasn't moved.
Terrain_Layer :: struct {
	texture:        ^sdl.Texture,
	camera:         Orbit,
	detail, filter: int,
	valid:          bool,
}

terrain_layer :: proc(r: ^sdl.Renderer, a: Region, c: Orbit, frame: ^raster.Frame) -> bool {
	layer := &scenery.base
	if layer.texture != nil && (int(layer.texture.w) != a.w || int(layer.texture.h) != a.h) {
		sdl.DestroyTexture(layer.texture)
		layer^ = {}
	}
	if layer.texture == nil && a.w * a.h <= 4096 * 2160 {
		layer.texture = sdl.CreateTexture(r, .RGBA32, .TARGET, i32(a.w), i32(a.h))
	}
	if frame != nil ||
	   !layer.valid ||
	   layer.camera != c ||
	   layer.detail != desk.prefs.detail ||
	   layer.filter != desk.prefs.filter {
		layer.valid = false
		if layer.texture == nil || !sdl.SetRenderTarget(r, layer.texture) {
			return relief_draw(
				r,
				a,
				active_atlas(),
				active_heights(),
				c.center,
				c.distance,
				c.yaw,
				c.pitch,
				frame,
			)
		}
		dialog_color(r, 0x9EB2C0)
		_ = sdl.RenderClear(r)
		ok := relief_draw(
			r,
			{0, 0, a.w, a.h},
			active_atlas(),
			active_heights(),
			c.center,
			c.distance,
			c.yaw,
			c.pitch,
			frame,
		)
		if !sdl.SetRenderTarget(r, nil) || !ok {return false}
		layer.camera, layer.detail, layer.filter = c, desk.prefs.detail, desk.prefs.filter
		layer.valid = true
	}
	dst := sdl.FRect{f32(a.x), f32(a.y), f32(a.w), f32(a.h)}
	return sdl.RenderTexture(r, layer.texture, nil, &dst)
}
