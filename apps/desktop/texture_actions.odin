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
	options := view.options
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
	case:
		return
	}
	result, valid := texture.edit(view.source, options)
	if !valid {view.status = "Edit failed."; return}
	defer delete(result.pixels)
	if !preview_upload(
		view,
		r,
		result.pixels[:],
		result.width,
		result.height,
	) {view.status = "Texture upload failed."; return}
	view.options = options
	view.texture_dirty =
		options.flip_x || options.flip_y || options.alpha != nil || options.width > 0
	if index == 5 {view.zoom = 1}
	view.status = index == 5 ? "Original restored." : "Export a copy to keep your edits."
}

texture_export :: proc(view: ^Preview, as_paa: bool) -> string {
	result, ok := texture.edit(view.source, view.options)
	if !ok {return "Cannot prepare pixels for export."}
	defer delete(result.pixels)
	w, h := result.width, result.height
	if as_paa && (w < 4 || h < 4 || (w & (w - 1)) != 0 || (h & (h - 1)) != 0) {
		return "PAA needs powers of two of at least 4 px. Resize with a3wb texture."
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
		view.exported = fmt.aprintf("Saved %s", os.base(path))
		return view.exported
	}
	return "No free export name beside source."
}
