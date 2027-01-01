// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "../../core/paa"
import "../../core/workspace"
import "core:fmt"
import "core:strings"
import sdl "vendor:sdl3"

Preview :: struct {
	texture:       ^sdl.Texture,
	width, height: f32,
	zoom:          f32,
	status:        cstring,
}

open_path :: proc(view: ^Preview, renderer: ^sdl.Renderer, path: string) -> bool {
	if len(path) >= 4 && strings.equal_fold(path[len(path) - 4:], ".paa") {
		data, ok := input.read(path, 128 << 20)
		if !ok {
			view.status = "Cannot read texture. Input limit is 128 MiB."
			return false
		}
		defer delete(data)
		image, err := paa.decode(data)
		if err != .None {
			fmt.eprintln("PAA:", err)
			view.status = "Unsupported or damaged PAA. Expected a DXT1 or DXT5 texture."
			return false
		}
		defer delete(image.pixels)
		texture := sdl.CreateTexture(
			renderer,
			.RGBA32,
			.STATIC,
			i32(image.width),
			i32(image.height),
		)
		if texture == nil ||
		   !sdl.UpdateTexture(texture, nil, raw_data(image.pixels), i32(image.width * 4)) {
			if texture != nil {sdl.DestroyTexture(texture)}
			view.status = "Texture upload failed."
			return false
		}
		sdl.SetTextureScaleMode(texture, .NEAREST)
		if view.texture != nil {sdl.DestroyTexture(view.texture)}
		view^ = Preview {
			texture,
			f32(image.width),
			f32(image.height),
			1,
			"Scroll to zoom. Double-click to fit.",
		}
		return true
	}

	switch workspace.detect(path) {
	case .Mission:
		view.status = "Eden mission"
	case .Addon:
		view.status = "Arma 3 addon"
	case .HEMTT:
		view.status = "HEMTT project"
	case .Unknown:
		view.status = "Choose a mission, addon or PAA texture."
		return false
	}
	if view.texture != nil {sdl.DestroyTexture(view.texture)}
	view.texture = nil
	return true
}

draw_preview :: proc(view: Preview, renderer: ^sdl.Renderer) -> bool {
	w, h: i32
	if !sdl.GetRenderOutputSize(renderer, &w, &h) {return false}
	if !sdl.SetRenderDrawColor(renderer, 29, 32, 36, 255) ||
	   !sdl.RenderClear(renderer) {return false}
	if view.texture != nil && w > 48 && h > 96 {
		scale := view.zoom * min(f32(w - 48) / view.width, f32(h - 96) / view.height)
		width, height := scale * view.width, scale * view.height
		rect := sdl.FRect{(f32(w) - width) / 2, (f32(h) - height) / 2 + 16, width, height}
		if !sdl.RenderTexture(renderer, view.texture, nil, &rect) {return false}
	}
	bar := sdl.FRect{0, 0, f32(w), 44}
	if !sdl.SetRenderDrawColor(renderer, 38, 42, 47, 255) ||
	   !sdl.RenderFillRect(renderer, &bar) {return false}
	if !sdl.SetRenderDrawColor(renderer, 231, 235, 240, 255) {return false}
	if !sdl.RenderDebugText(renderer, 18, 18, view.status) {return false}
	if view.texture != nil && w > 780 {
		size := fmt.ctprintf("%d x %d px", int(view.width), int(view.height))
		if !sdl.RenderDebugText(renderer, f32(w - 154), 18, size) {return false}
	}
	return sdl.RenderPresent(renderer)
}
