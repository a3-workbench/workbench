// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

// Drawing and pointer hit tests use the same rectangles.
texture_region :: proc(w, i: int) -> Region {
	x := w - 236
	switch i {
	case 0, 1:
		return {x + 113 * i, 242, 107, 30}
	case 2:
		return {x, 408, 32, 30}
	case 3:
		return {x + 102, 408, 32, 30}
	case 4:
		return {120, 40, 66, 31}
	case 5:
		return {278, 40, 86, 31}
	case 6, 7:
		return {x + (i - 6) * 113, 487, 107, 31}
	case 8:
		return {9, 40, 85, 31}
	case 9, 10:
		return {190 + (i - 9) * 35, 40, 32, 31}
	case 11, 12, 13, 14:
		return {x + (i - 11) * 56, 303, 52, 30}
	case 16, 17:
		return {370 + (i - 16) * 58, 40, 56, 31}
	case 18, 19:
		return {x + 150 + (i - 18) * 36, 118, 34, 30}
	case 20:
		return {x, 198, 55, 30}
	case 21:
		return {x + 58, 198, 43, 30}
	case 22, 23, 24, 25:
		return {x + 104 + (i - 22) * 30, 198, 26, 30}
	case 26, 27:
		return {x + (i - 26) * 79, 340, 65, 30}
	case 28:
		return {x + 149, 340, 71, 30}
	case 15:
		return {x + 140, 408, 80, 30}
	}
	return {}
}

texture_button :: proc(w, index: int) -> (int, int) {
	b := texture_region(w, index)
	return b.x, b.y
}

texture_size :: proc(v: ^Preview) -> (int, int) {
	if v.options.width > 0 {return v.options.width, v.options.height}
	return v.source.width, v.source.height
}

texture_controls :: proc(v: ^Preview, r: ^sdl.Renderer, w: int) {
	icons := [?]Icon {
		.Rotate,
		.Rotate,
		.Minus,
		.Plus,
		.Maximize,
		.Undo,
		.Save,
		.Save,
		.Folder,
		.ZoomOut,
		.ZoomIn,
		.Grid,
		.Grid,
		.Grid,
		.Grid,
		.Image,
	}
	s := &v.tex_view
	level := s.history[s.cursor].level
	count := texture_levels(s)
	for label, i in Texture_Actions {
		title := label
		if i == 26 || i == 27 {
			tw, th := texture_size(v)
			if s.field != 0 {tw, th = s.dims.x, s.dims.y}
			title = fmt.tprintf("%d", tw if i == 26 else th)
		}
		b := texture_region(w, i)
		active :=
			i == 0 && v.options.flip_x ||
			i == 1 && v.options.flip_y ||
			i == 15 && v.options.alpha == nil
		if i >= 11 && i <= 14 {
			scale := 25 << uint(i - 11)
			tw, th := texture_size(v)
			active =
				tw == max(1, (v.source.width * scale + 50) / 100) &&
				th == max(1, (v.source.height * scale + 50) / 100)
		}
		if i >= 20 && i <= 25 {active = i - 20 == s.channel}
		if i == 26 || i == 27 {active = i - 25 == s.field}
		color := Ink
		if i == 16 && s.cursor == 0 ||
		   i == 17 && s.cursor == s.last ||
		   i == 18 && level == 0 ||
		   i == 19 && level + 1 >= count ||
		   i == 28 && s.field == 0 {color = Soft}
		bg := Raised
		if i == 4 || i == 5 || i == 8 || i == 9 || i == 10 {bg = Pane}
		if inside(b) {bg = Border}
		if active {bg = Chosen; color = Accent}
		if i == 7 {bg = 0xA3EFDA if inside(b) else Accent; color = Edge}
		dialog_rect(r, b.x, b.y, b.w, b.h, bg)
		with_icon := i >= 2 && i <= 10
		width := ui_width(title)
		if with_icon {width += 16 if title == "" else 24}
		offset := b.x + (b.w - width) / 2
		if with_icon {icon(r, offset, b.y + 7, icons[i], color); offset += 24}
		if title != "" {ui_text(r, offset, b.y + 6, title, color)}
	}
}

texture_toolbar :: proc(v: ^Preview, r: ^sdl.Renderer, w, h: int) {
	dialog_rect(r, 0, 0, w, 36, Edge)
	brand(r, 13, 8)
	ui_text(r, 43, 9, "Workbench", Ink, true)
	icon(r, 178, 10, .Image, Accent)
	ui_text(r, 203, 9, os.base(v.path), Ink, false, w - 355)
	ui_text(r, w - 119, 9, "Texture editor", Soft)
	dialog_rect(r, 0, 36, w, 39, Pane)
	dialog_rect(r, 0, 75, w, 1, Edge)
	for x in ([2]int{105, 266}) {dialog_rect(r, x, 45, 1, 21, Border)}
	dialog_rect(r, 0, h - 28, w, 28, Edge)
	ui_text(r, 12, h - 23, v.status, Soft, false, w - 40)
	tw, th := texture_size(v)
	info := fmt.tprintf("%d × %d px", tw, th)
	ui_text(r, w - 16 - ui_width(info), 46, info, Ink)
	if w > 750 {
		ui_text(r, w - 235, 46, fmt.tprintf("Fit × %.2f", v.zoom), Soft)
	}
}

texture_inspector :: proc(v: ^Preview, r: ^sdl.Renderer, w, h: int) {
	x := w - 252
	dialog_rect(r, x, 76, 252, h - 104, Pane)
	dialog_rect(r, x, 76, 1, h - 104, Edge)
	icon(r, x + 16, 89, .Settings, Soft)
	ui_text(r, x + 42, 88, "Inspector", Ink, true)
	dialog_rect(r, x, 114, 252, 1, Edge)
	s := &v.tex_view
	level := s.history[s.cursor].level
	count := texture_levels(s)
	ui_text(r, x + 16, 124, fmt.tprintf("Mip %d of %d", level + 1, count), Ink)
	ui_text(r, x + 16, 157, fmt.tprintf("%d × %d px", v.source.width, v.source.height), Soft)
	ui_text(r, x + 16, 177, "Preview channels", Soft)
	ui_text(r, x + 16, 280, "Resize", Soft)
	ui_text(r, x + 84, 346, "×", Soft)
	ui_text(r, x + 16, 385, "Alpha", Soft)
	dialog_rect(r, x + 16, 408, 134, 30, Edge)
	value := "Auto"
	if alpha, ok := v.options.alpha.?; ok {value = fmt.tprintf("%d", alpha)}
	ui_text(r, x + 83 - ui_width(value) / 2, 414, value, Ink)
	dialog_rect(r, x + 16, 451, 220, 1, Border)
	ui_text(r, x + 16, 462, "Export a copy", Ink, true)
	if h > 580 {ui_text(r, x + 16, 530, "Copies stay beside the source.", Soft)}
	texture_controls(v, r, w)
}

draw_preview :: proc(view: ^Preview, r: ^sdl.Renderer) -> bool {
	w, h, ok := display_size(r)
	desk.w, desk.h = w, h
	if !ok {return false}
	dialog_color(r, 0x171B20)
	if !sdl.RenderClear(r) {return false}
	if view.mod.active {return draw_mod(view, r, w, h)}
	if view.model.active {return draw_model(view, r, w, h)}
	if view.sound.active {return draw_audio(view, r, w, h)}
	if view.texture == nil {return draw_map(view, r, w, h)}
	desk.count = 0
	top := 76
	available := h - top - 28
	viewport := w - 252
	if viewport > 48 && available > 48 {
		tw, th := texture_size(view)
		sw, sh := f32(tw), f32(th)
		fit := min(f32(viewport - 48) / sw, f32(available - 48) / sh)
		width, height := sw * fit * view.zoom, sh * fit * view.zoom
		rect := sdl.FRect {
			(f32(viewport) - width) / 2,
			f32(top) + (f32(available) - height) / 2,
			width,
			height,
		}
		left, right := max(0, int(rect.x)), min(viewport, int(rect.x + width))
		start, end := max(top, int(rect.y)), min(h - 28, int(rect.y + height))
		dialog_rect(r, left, start, right - left, end - start, 0x343941)
		for y := start; y < end; y += 16 {
			for x := left + 16 * (((y - start) / 16) % 2); x < right; x += 32 {
				dialog_rect(r, x, y, min(16, right - x), min(16, end - y), 0x414750)
			}
		}
		if !sdl.RenderTexture(r, view.texture, nil, &rect) {return false}
	}
	texture_toolbar(view, r, w, h)
	texture_inspector(view, r, w, h)
	return present_editor(r)
}
