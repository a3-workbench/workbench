// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/paa"
import tex "../../core/texture"
import "../../core/workspace"
import "core:fmt"
import "core:strings"
import sdl "vendor:sdl3"

Preview :: struct {
	scene:          Mission_Map,
	texture:        ^sdl.Texture,
	source:         paa.Image,
	options:        tex.Edit,
	path, exported: string,
	zoom:           f32,
	status:         string,
}

destroy_preview :: proc(view: ^Preview) {
	if view.texture != nil {sdl.DestroyTexture(view.texture)}
	delete(view.source.pixels)
	delete(view.scene.data)
	delete(view.scene.points)
	delete(view.path)
	delete(view.exported)
	view^ = {}
}

preview_upload :: proc(view: ^Preview, r: ^sdl.Renderer, pixels: []u8) -> bool {
	w, h := view.source.width, view.source.height
	next := sdl.CreateTexture(r, .RGBA32, .STATIC, i32(w), i32(h))
	if next == nil {return false}
	if !sdl.UpdateTexture(next, nil, raw_data(pixels), i32(w * 4)) ||
	   !sdl.SetTextureBlendMode(next, sdl.BLENDMODE_BLEND) {
		sdl.DestroyTexture(next)
		return false
	}
	sdl.SetTextureScaleMode(next, .NEAREST)
	if view.texture != nil {sdl.DestroyTexture(view.texture)}
	view.texture = next
	return true
}

open_path :: proc(view: ^Preview, r: ^sdl.Renderer, path: string) -> bool {
	ext := strings.to_lower(path[max(0, len(path) - 4):], context.temp_allocator)
	if ext == ".sqm" {return open_map(view, path)}
	if ext == ".paa" || ext == ".png" {
		src, err := tex.load(path)
		if err != "" {view.status = err; return false}
		next := Preview {
			source = src,
			path   = strings.clone(path),
			zoom   = 1,
			status = "Scroll to zoom. Double-click to fit.",
		}
		if !preview_upload(&next, r, src.pixels) {
			destroy_preview(&next)
			view.status = "Texture upload failed."
			return false
		}
		destroy_preview(view)
		view^ = next
		return true
	}
	status: string
	switch workspace.detect(path) {
	case .Mission:
		return open_map(view, fmt.tprintf("%s/mission.sqm", path))
	case .Addon:
		status = "Arma 3 addon"
	case .HEMTT:
		status = "HEMTT project"
	case .Unknown:
		view.status = "Choose a mission, addon, PNG or PAA texture."
		return false
	}
	destroy_preview(view)
	view.status = status
	return true
}

preview_event :: proc(view: ^Preview, r: ^sdl.Renderer, event: ^sdl.Event) {
	if view.scene.data != nil {map_event(&view.scene, r, event); return}
	if view.texture == nil {return}
	if event.type == .MOUSE_WHEEL {
		y := event.wheel.y
		if event.wheel.direction == .FLIPPED {y = -y}
		view.zoom = clamp(view.zoom * (1 + 0.15 * clamp(y, -3, 3)), 0.1, 32)
		return
	}
	if event.type != .MOUSE_BUTTON_DOWN || event.button.button != sdl.BUTTON_LEFT {return}
	if !sdl.ConvertEventToRenderCoordinates(r, event) {return}
	w, h: i32
	if !sdl.GetRenderOutputSize(r, &w, &h) {return}
	x, y := int(event.button.x), int(event.button.y)
	if y >= texture_bar_height(int(w)) {
		if event.button.clicks == 2 {view.zoom = 1}
		return
	}
	for _, i in Texture_Actions {
		bx, by := texture_button(int(w), i)
		if x >= bx && x < bx + 88 && y >= by && y < by + 28 {
			texture_action(view, r, i)
			return
		}
	}
}
