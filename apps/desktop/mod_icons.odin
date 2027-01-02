// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "../../core/paa"
import "../../core/texture"
import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Mod_Picture :: struct {
	row:   int,
	image: ^sdl.Texture,
}
mod_icons: [MOD_ROWS]Mod_Picture

clear_mod_icons :: proc() {
	for &s in mod_icons {if s.image != nil {sdl.DestroyTexture(s.image)}; s = {}}
}

// Restrict metadata to literal filenames alongside mod.cpp.
mod_logo_name :: proc(text: string) -> string {
	for line in strings.split(text, "\n", context.temp_allocator) {
		i := strings.index_byte(line, '=')
		if i < 0 {continue}
		key := strings.trim_space(line[:i])
		if !strings.equal_fold(key, "logo") && !strings.equal_fold(key, "picture") {continue}
		value := strings.trim_space(line[i + 1:])
		if len(value) < 5 || value[0] != '"' {continue}
		end := strings.index_byte(value[1:], '"')
		if end <= 0 || end > 128 {continue}
		name := value[1:1 + end]
		ext := os.ext(name)
		if !strings.equal_fold(ext, ".paa") && !strings.equal_fold(ext, ".png") {continue}
		valid := true
		for ch in name {if ch < 32 || ch == '/' || ch == '\\' || ch == ':' {valid = false; break}}
		if valid {return name}
	}
	return ""
}

mod_picture :: proc(r: ^sdl.Renderer, folder: string) -> ^sdl.Texture {
	root := os.dir(folder)
	meta, _ := input.read(fmt.tprintf("%s/mod.cpp", root), 64 << 10)
	defer delete(meta)
	for candidate in ([5]string{mod_logo_name(string(meta)), "logo.paa", "logo.png", "picture.paa", "preview.png"}) {
		if candidate == "" {continue}
		source, ok := input.read(fmt.tprintf("%s/%s", root, candidate), 2 << 20)
		if !ok {continue}
		defer delete(source)
		img: paa.Image
		if strings.equal_fold(os.ext(candidate), ".png") {
			if len(source) < 24 ||
			   source[16] != 0 ||
			   source[17] != 0 ||
			   source[18] > 4 ||
			   source[20] != 0 ||
			   source[21] != 0 ||
			   source[22] > 4 {continue}
			img, ok = texture.load_png(source)
			if !ok {continue}
		} else {
			err: paa.Error
			img, err = paa.decode(source)
			if err != .None {continue}
		}
		defer delete(img.pixels)
		if img.width > 1280 || img.height > 1280 {continue}
		tex := sdl.CreateTexture(r, .RGBA32, .STATIC, i32(img.width), i32(img.height))
		if tex == nil {return nil}
		if !sdl.UpdateTexture(
			tex,
			nil,
			raw_data(img.pixels),
			i32(img.width * 4),
		) {sdl.DestroyTexture(tex); return nil}
		sdl.SetTextureBlendMode(tex, sdl.BLENDMODE_BLEND)
		return tex
	}
	return nil
}

draw_mod_icon :: proc(r: ^sdl.Renderer, row, slot_index, x, y: int) {
	slot := &mod_icons[slot_index]
	item := mod_selector.folders[row]
	if slot.row != row + 1 {
		if slot.image != nil {sdl.DestroyTexture(slot.image)}
		slot^ = {row + 1, mod_picture(r, item.path)}
	}
	if slot.image != nil {
		w, h: f32
		if !sdl.GetTextureSize(slot.image, &w, &h) {return}
		scale := f32(26) / f32(max(w, h))
		sw, sh := f32(w) * scale, f32(h) * scale
		sdl.RenderTexture(
			r,
			slot.image,
			nil,
			&sdl.FRect{f32(x + 13) - sw / 2, f32(y + 13) - sh / 2, sw, sh},
		)
	} else {
		dialog_rect(r, x, y, 26, 26, Edge)
		for ch in item.title {if ch == '@' || ch == ' ' {continue}; letter := fmt.tprintf("%c", ch); ui_text(r, x + 13 - ui_width(letter) / 2, y + 4, letter, Soft); break}
	}
}
