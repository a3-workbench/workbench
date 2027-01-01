// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/texture"
import "core:fmt"
import "core:image/png"
import "core:os"
import sdl "vendor:sdl3"

Texture_Actions :: [?]string {
	"Flip X",
	"Flip Y",
	"",
	"",
	"Fit",
	"Reset",
	"PNG",
	"PAA",
	"Open",
	"",
	"",
	"25%",
	"50%",
	"100%",
	"200%",
	"Source",
	"Undo",
	"Redo",
	"-",
	"+",
	"RGBA",
	"RGB",
	"R",
	"G",
	"B",
	"A",
	"",
	"",
	"Apply",
}


texture_click :: proc(view: ^Preview, r: ^sdl.Renderer, w, h, x, y, clicks: int) {
	for _, i in Texture_Actions {
		b := texture_region(w, i)
		if x >= b.x && x < b.x + b.w && y >= b.y && y < b.y + b.h {
			texture_action(view, r, i)
			return
		}
	}
	if clicks == 2 && y >= 76 && y < h - 28 && x < w - 252 {view.zoom = 1}
}

texture_action :: proc(view: ^Preview, r: ^sdl.Renderer, index: int) {
	s := &view.tex_view
	next := s.history[s.cursor]
	options := view.options
	if index < 26 {s.field = 0}
	switch index {
	case 0:
		options.flip_x = !options.flip_x
	case 1:
		options.flip_y = !options.flip_y
	case 2, 3:
		alpha, ok := options.alpha.?
		base := ok ? int(alpha) : 255
		options.alpha = u8(clamp(base + (index == 2 ? -17 : 17), 0, 255))
	case 4:
		view.zoom = 1; return
	case 5:
		options = {}
	case 6, 7:
		delete(view.exported)
		view.exported = ""
		view.status = texture_export(view, index == 7)
		return
	case 8:
		choose_file(desk.window)
		return
	case 9, 10:
		view.zoom = clamp(view.zoom * (0.8 if index == 9 else 1.25), 0.1, 32)
		return
	case 11, 12, 13, 14:
		scale := 25 << uint(index - 11)
		options.width = max(1, (view.source.width * scale + 50) / 100)
		options.height = max(1, (view.source.height * scale + 50) / 100)
		if !texture.valid_size(options.width, options.height) {
			view.status = "Resize exceeds the maximum texture dimensions."
			return
		}
	case 15:
		options.alpha = nil
	case 16, 17:
		i := s.cursor + (-1 if index == 16 else 1)
		if i >= 0 && i <= s.last {_ = texture_apply(view, r, s.history[i], s.channel, i)}
		return
	case 18, 19:
		next.level += -1 if index == 18 else 1
		if next.level < 0 || next.level >= texture_levels(s) {return}
		options.width, options.height = 0, 0
	case 20, 21, 22, 23, 24, 25:
		_ = texture_apply(view, r, next, index - 20)
		return
	case 26, 27:
		texture_dimensions(view, index - 25)
		return
	case 28:
		if s.field == 0 {return}
		if !texture.valid_size(
			s.dims.x,
			s.dims.y,
		) {view.status = "Use 1–8192 pixels per side, at most 16 megapixels."; return}
		options.width, options.height = s.dims.x, s.dims.y
	case:
		return
	}
	next.options = options
	if index == 5 {
		if texture_apply(view, r, {}, 0) {view.zoom = 1; view.status = "Original restored."}
	} else {_ = texture_apply(view, r, next, s.channel)}
}

texture_export :: proc(view: ^Preview, as_paa: bool) -> string {
	result, ok := texture.edit(view.source, view.options)
	if !ok {return "Cannot prepare pixels for export."}
	defer delete(result.pixels)
	w, h := result.width, result.height
	if as_paa && (w < 4 || h < 4 || (w & (w - 1)) != 0 || (h & (h - 1)) != 0) {
		return "PAA needs powers of two of at least 4 px. Use the resize fields."
	}
	encoded: [dynamic]u8
	defer delete(encoded)
	if png.save_to_buffer(&encoded, &result) != nil {return "Cannot encode PNG."}
	ext := as_paa ? ".paa" : ".png"
	stem := view.path[:len(view.path) - 4]
	for i in 1 ..= 999 {
		path := fmt.tprintf("%s-edit-%d%s", stem, i, ext)
		if os.exists(path) {continue}
		message: string
		if as_paa {
			message = texture.encode_paa(path, encoded[:], w, h)
		} else {
			message = texture.write_new(path, encoded[:])
		}
		if message != "" {return message}
		view.texture_dirty = false
		view.tex_view.saved = view.tex_view.history[view.tex_view.cursor]
		view.exported = fmt.aprintf("Saved %s", os.base(path))
		return view.exported
	}
	return "No free export name beside source."
}
