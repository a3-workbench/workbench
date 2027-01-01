// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

texture_columns :: proc(w: int) -> int {return clamp((w - 12) / 94, 1, len(Texture_Actions))}

texture_bar_height :: proc(w: int) -> int {
	cols := texture_columns(w)
	return 40 + 34 * ((len(Texture_Actions) + cols - 1) / cols)
}

texture_button :: proc(w, index: int) -> (int, int) {
	cols := texture_columns(w)
	return 10 + 94 * (index % cols), 34 + 34 * (index / cols)
}

texture_toolbar :: proc(view: Preview, r: ^sdl.Renderer, w: int) {
	dialog_rect(r, 0, 0, w, texture_bar_height(w), 0x24292F)
	dialog_text(r, 12, 13, os.base(view.path), D_Text, max(0, (w - 250) / 8))
	alpha := "Source"
	if a, ok := view.options.alpha.?; ok {alpha = fmt.tprintf("%d", a)}
	details := fmt.tprintf("%d x %d  Alpha %s", view.source.width, view.source.height, alpha)
	dialog_text(r, w - 12 - len(details) * 8, 13, details, D_Muted)
	for name, i in Texture_Actions {
		x, y := texture_button(w, i)
		active := i == 0 && view.options.flip_x || i == 1 && view.options.flip_y
		bg := i >= 6 ? 0x365A73 : 0x343C44
		dialog_rect(r, x, y, 88, 28, bg)
		if active {dialog_rect(r, x, y, 88, 28, D_Accent, true)}
		dialog_text(r, x + (88 - len(name) * 8) / 2, y + 10, name, active ? D_Accent : D_Text)
	}
}

draw_preview :: proc(view: Preview, r: ^sdl.Renderer) -> bool {
	rw, rh: i32
	if !sdl.GetRenderOutputSize(r, &rw, &rh) {return false}
	w, h := int(rw), int(rh)
	dialog_color(r, 0x171B20)
	if !sdl.RenderClear(r) {return false}
	if view.scene.data != nil {return draw_map(view, r, w, h)}
	if view.texture == nil {
		dialog_text(r, 18, 18, view.status)
		return sdl.RenderPresent(r)
	}
	top := texture_bar_height(w)
	available := h - top - 32
	if w > 32 && available > 32 {
		sw, sh := f32(view.source.width), f32(view.source.height)
		fit := min(f32(w - 32) / sw, f32(available - 32) / sh)
		width, height := sw * fit * view.zoom, sh * fit * view.zoom
		rect := sdl.FRect {
			(f32(w) - width) / 2,
			f32(top) + (f32(available) - height) / 2,
			width,
			height,
		}
		// Clip the transparency grid to the visible part of the texture.
		left, right := max(0, int(rect.x)), min(w, int(rect.x + width))
		start, end := max(top, int(rect.y)), min(h - 32, int(rect.y + height))
		dialog_rect(r, left, start, right - left, end - start, 0x343941)
		for y := start; y < end; y += 16 {
			for x := left + 16 * (((y - start) / 16) % 2); x < right; x += 32 {
				dialog_rect(r, x, y, min(16, right - x), min(16, end - y), 0x414750)
			}
		}
		if !sdl.RenderTexture(r, view.texture, nil, &rect) {return false}
	}
	texture_toolbar(view, r, w)
	dialog_rect(r, 0, h - 32, w, 32, 0x24292F)
	dialog_text(r, 12, h - 20, view.status, D_Text, max(0, (w - 110) / 8))
	dialog_text(r, w - 92, h - 20, fmt.tprintf("Fit x%.2f", view.zoom), D_Muted)
	return sdl.RenderPresent(r)
}
