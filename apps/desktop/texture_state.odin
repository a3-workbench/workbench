// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "../../core/paa"
import "../../core/texture"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Texture_Edit :: struct {
	options: texture.Edit,
	level:   int,
}

Texture_View :: struct {
	levels:       int,
	data:         []u8,
	history:      [33]Texture_Edit,
	cursor, last: int,
	channel:      int,
	field:        int,
	dims:         [2]int,
	replace:      bool,
	saved:        Texture_Edit,
}

texture_source :: proc(path: string) -> (paa.Image, []u8, string) {
	if strings.equal_fold(os.ext(path), ".png") {
		src, err := texture.load(path)
		return src, nil, err
	}
	data, ok := input.read(path, 128 << 20)
	if !ok {return {}, nil, "Cannot read texture (128 MiB limit)."}
	src, err := paa.decode(data)
	if err != .None {delete(data); return {}, nil, "Expected a supported DXT1 or DXT5 PAA."}
	return src, data, ""
}

texture_channels :: proc(pixels: []u8, channel: int) {
	if channel == 0 {return}
	for i := 0; i < len(pixels); i += 4 {
		if channel > 1 {
			value := pixels[i + channel - 2]
			pixels[i], pixels[i + 1], pixels[i + 2] = value, value, value
		}
		pixels[i + 3] = 255
	}
}

// Only replace the source level after decoding, transforming and uploading
// all succeed. History stores edit parameters, never a copy of an image.
texture_apply :: proc(
	v: ^Preview,
	r: ^sdl.Renderer,
	next: Texture_Edit,
	channel: int,
	cursor := -1,
) -> bool {
	s := &v.tex_view
	old := s.history[s.cursor]
	src := v.source
	changed := old.level != next.level
	committed := false
	if changed {
		err: paa.Error
		src, err = paa.decode(s.data, next.level)
		if err != .None {v.status = "Cannot decode that mip level."; return false}
	}
	defer if changed && !committed {delete(src.pixels)}
	result, valid := texture.edit(src, next.options)
	if !valid {v.status = "Invalid texture dimensions."; return false}
	defer delete(result.pixels)
	texture_channels(result.pixels[:], channel)
	if !preview_upload(v, r, result.pixels[:], result.width, result.height) {
		v.status = "Texture upload failed."
		return false
	}
	if changed {delete(v.source.pixels); v.source = src}
	committed = true
	if cursor >= 0 {
		s.cursor = cursor
	} else if next != old {
		if s.cursor == len(s.history) - 1 {
			copy(s.history[:], s.history[1:])
			s.cursor -= 1
		}
		s.cursor += 1
		s.history[s.cursor] = next
		s.last = s.cursor
	}
	v.options = next.options
	s.channel = channel
	s.field = 0
	v.texture_dirty = next != s.saved && next.options != texture.Edit{}
	v.status =
		"Channel isolation affects preview only." if channel > 0 else "Export a copy to keep edits."
	return true
}

texture_dimensions :: proc(v: ^Preview, field: int) {
	s := &v.tex_view
	if s.field == 0 {s.dims.x, s.dims.y = texture_size(v)}
	s.field = field
	s.replace = true
	v.status = "Enter dimensions in pixels. Tab switches fields. Enter applies."
}

texture_key :: proc(v: ^Preview, r: ^sdl.Renderer, k: sdl.KeyboardEvent) {
	s := &v.tex_view
	code := k.scancode
	if k.mod & sdl.KMOD_CTRL != {} {
		if code == .Z || code == .Y {
			redo := code == .Y || k.mod & sdl.KMOD_SHIFT != {}
			texture_action(v, r, 17 if redo else 16)
		}
		return
	}
	if s.field == 0 {
		if code == .PAGEUP ||
		   code == .PAGEDOWN {texture_action(v, r, 18 if code == .PAGEUP else 19)}
		return
	}
	value := &s.dims[s.field - 1]
	#partial switch code {
	case .ESCAPE:
		s.field = 0; v.status = "Resize cancelled."
	case .TAB:
		texture_dimensions(v, 3 - s.field)
	case .RETURN, .KP_ENTER:
		texture_action(v, r, 28)
	case .BACKSPACE:
		value^ = 0 if s.replace else value^ / 10
		s.replace = false
	case:
		digit := -1
		if code >= ._1 && code <= ._9 {digit = int(code) - int(sdl.Scancode._1) + 1}
		if code >= .KP_1 && code <= .KP_9 {digit = int(code) - int(sdl.Scancode.KP_1) + 1}
		if code == ._0 || code == .KP_0 {digit = 0}
		if digit < 0 {return}
		if s.replace {value^ = 0; s.replace = false}
		if value^ < 1000 {value^ = 10 * value^ + digit}
	}
}

texture_levels :: proc(s: ^Texture_View) -> int {
	if s.levels == 0 {s.levels = max(1, paa.mip_count(s.data))}
	return s.levels
}
