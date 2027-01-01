// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/texture"
import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

texture_smoke :: proc(r: ^sdl.Renderer) -> bool {
	root, err := os.make_directory_temp("", "a3wb-preview-", context.temp_allocator)
	if err != nil {return false}
	defer os.remove_all(root)
	path := fmt.tprintf("%s/check.paa", root)
	// odinfmt: disable
	fixture := []u8{
		1, 255, 0, 0,
		4, 0, 4, 0, 8, 0, 0, 0, 248, 31, 0, 1, 0, 0, 0,
		2, 0, 2, 0, 8, 0, 0, 31, 0, 0, 0, 0, 0, 0, 0,
		0, 0, 0, 0, 0, 0,
	}
	// odinfmt: enable
	if os.write_entire_file(path, fixture) != nil {return false}
	view: Preview
	defer destroy_preview(&view)
	if !open_path(&view, r, path) || !draw_preview(&view, r) {return false}
	if !texture_edit_smoke(&view, r) {return false}
	event: sdl.Event
	event.type = .MOUSE_WHEEL
	event.wheel.y = 1
	preview_event(&view, r, &event)
	if view.zoom <= 1 {return false}
	w, h: i32
	if !sdl.GetRenderOutputSize(r, &w, &h) {return false}
	actions := [8]int{0, 1, 2, 6, 14, 6, 5, 4}
	for i in actions {
		x, y := texture_button(int(w), i)
		event = {}
		event.type = .MOUSE_BUTTON_DOWN
		event.button.button = sdl.BUTTON_LEFT
		event.button.x = f32(x + 12)
		event.button.y = f32(y + 12)
		preview_event(&view, r, &event)
		if !draw_preview(&view, r) {return false}
	}
	if view.zoom != 1 ||
	   view.options.flip_x ||
	   view.options.flip_y ||
	   view.options.alpha != nil {return false}
	if !os.is_file(fmt.tprintf("%s/check-edit-1.png", root)) {return false}
	if !open_path(&view, r, fmt.tprintf("%s/check-edit-2.png", root)) {return false}
	if open_path(&view, r, fmt.tprintf("%s/absent.png", root)) {return false}
	p := view.source.pixels
	if len(p) != 256 || p[0] != 255 || p[252] != 0 || p[254] != 255 || p[255] != 238 {return false}
	original, message := texture.load(path)
	if message != "" {return false}
	defer delete(original.pixels)
	if !open_path(&view, r, path) {return false}
	return original.pixels[2] == 255 && original.pixels[3] == 255 && draw_preview(&view, r)
}

texture_edit_smoke :: proc(v: ^Preview, r: ^sdl.Renderer) -> bool {
	texture_action(v, r, 19)
	if v.texture_dirty || v.source.width != 2 || v.source.pixels[2] != 255 {return false}
	texture_action(v, r, 16)
	if v.source.width != 4 {return false}
	texture_action(v, r, 17)
	if v.source.width != 2 {return false}
	texture_action(v, r, 5)
	for i in 20 ..= 25 {texture_action(v, r, i)}
	if v.tex_view.channel != 5 || v.texture_dirty {return false}
	texture_action(v, r, 26)
	for code in ([5]sdl.Scancode{._1, ._6, .TAB, ._8, .RETURN}) {
		texture_key(v, r, {scancode = code})
	}
	if v.options.width != 16 || v.options.height != 8 {return false}
	texture_key(v, r, {scancode = .Z, mod = sdl.KMOD_CTRL})
	if v.options.width != 0 {return false}
	texture_action(v, r, 0)
	texture_action(v, r, 17)
	if !v.options.flip_x || v.options.width != 0 {return false}
	texture_action(v, r, 5)
	return true
}
