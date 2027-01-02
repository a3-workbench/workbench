// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "../../core/paa"
import tex "../../core/texture"
import "../../core/workspace"
import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Preview :: struct {
	review:         Mission_Review,
	tex_view:       Texture_View,
	mod:            Mod_View,
	model:          Model_View,
	sound:          Audio_View,
	scene:          Mission_Map,
	texture:        ^sdl.Texture,
	source:         paa.Image,
	options:        tex.Edit,
	texture_dirty:  bool,
	path, exported: string,
	zoom:           f32,
	status:         string,
}

destroy_preview :: proc(view: ^Preview) {
	end_review(view)
	destroy_mod(&view.mod)
	destroy_model(&view.model)
	destroy_audio(&view.sound)
	if view.texture != nil {sdl.DestroyTexture(view.texture)}
	delete(view.source.pixels)
	delete(view.tex_view.data)
	delete(view.scene.companions)
	delete(view.scene.followers)
	history.destroy(&view.scene.history)
	waypoint_reset()
	close_script()
	reset_sculpt()
	destroy_attribute_edits(&view.scene)
	delete(view.scene.baseline)
	delete(view.scene.duplicates)
	delete(view.scene.links.rows)
	delete(view.scene.data)
	for name in view.scene.added_classes {delete(name)}
	delete(view.scene.added_classes)
	delete(view.scene.points)
	delete(view.path)
	delete(view.exported)
	view^ = {}
}

preview_upload :: proc(
	view: ^Preview,
	r: ^sdl.Renderer,
	pixels: []u8,
	width := 0,
	height := 0,
) -> bool {
	w, h := view.source.width, view.source.height
	if width > 0 && height > 0 {w, h = width, height}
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
	if rpt_path(path) {return open_rpt(path)}
	if view.mod.job.running {view.status = "Stop the active build before changing projects."; return false}
	if strings.equal_fold(os.base(path), "project.toml") &&
	   strings.equal_fold(os.base(os.dir(path)), ".hemtt") {
		root := os.dir(os.dir(path))
		return open_mod(view, "." if root == "" else root)
	}
	ext := strings.to_lower(path[max(0, len(path) - 4):], context.temp_allocator)
	if ext == ".fbx" {open_import(view, path); return true}
	if ext == ".obj" || ext == ".p3d" {return open_model(view, path)}
	if ext == ".wav" {return open_audio(view, path)}
	if ext == ".sqm" {return open_map(view, path)}
	if ext == ".paa" || ext == ".png" {
		src, data, err := texture_source(path)
		if err != "" {view.status = err; return false}
		next := Preview {
			source = src,
			tex_view = Texture_View{data = data},
			path = strings.clone(path),
			zoom = 1,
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
		return open_mod(view, path)
	case .Unknown:
		view.status = "Choose a mission, addon, texture, OBJ, P3D or WAV."
		return false
	}
	destroy_preview(view)
	view.scene = Mission_Map {
		selected = -1,
		zoom     = 1,
	}; desk.mode = .Map_View; desk.satellite = false
	view.status = status
	return true
}

preview_event :: proc(view: ^Preview, r: ^sdl.Renderer, event: ^sdl.Event) {
	if !attributes_open() &&
	   !script_open() &&
	   event.type == .KEY_DOWN &&
	   appearance_key(event.key) {return}
	if view.mod.active {mod_event(view, r, event); return}
	if view.model.active {model_event(view, r, event); return}
	if view.sound.active {audio_event(view, r, event); return}
	if view.texture == nil {desk_event(view, r, event); return}
	if event.type == .KEY_DOWN {texture_key(view, r, event.key); return}
	if event.type == .MOUSE_MOTION {
		if sdl.ConvertEventToRenderCoordinates(r, event) {
			desk.x = int(event.motion.x)
			desk.y = int(event.motion.y)
		}
		return
	}
	if event.type == .MOUSE_WHEEL {
		y := event.wheel.y
		if event.wheel.direction == .FLIPPED {y = -y}
		view.zoom = clamp(view.zoom * (1 + 0.15 * clamp(y, -3, 3)), 0.1, 32)
		return
	}
	if event.type != .MOUSE_BUTTON_DOWN || event.button.button != sdl.BUTTON_LEFT {return}
	if !sdl.ConvertEventToRenderCoordinates(r, event) {return}
	w, h, ok := display_size(r)
	if !ok {return}
	x, y := int(event.button.x), int(event.button.y)
	texture_click(view, r, int(w), int(h), x, y, int(event.button.clicks))
}
