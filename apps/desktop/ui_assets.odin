// SPDX-License-Identifier: MPL-2.0
package main

import sdl "vendor:sdl3"

// Keep this order in sync with icons() in ci/art.py.
Icon :: enum {
	Folder,
	Save,
	Undo,
	Redo,
	Pointer,
	Move,
	Focus,
	Grid,
	Map,
	Search,
	Settings,
	Layers,
	Box,
	Flag,
	Pin,
	Eye,
	Chevron,
	Cross,
	ZoomIn,
	ZoomOut,
	PanelLeft,
	PanelRight,
	Magnet,
	Ruler,
	Camera,
	Plus,
	Minus,
	Sun,
	Check,
	File,
	Image,
	Layout,
	Help,
	Globe,
	Command,
	Target,
	Home,
	Copy,
	Rotate,
	Trash,
	Maximize,
	Character,
	Player,
	Video,
}

// Two font weights share a single alpha texture with the toolbar icons.
// The first 1792 bytes are advances. Each glyph cell has a 3px left bearing.
ui_coverage := #load("art/ui.gray", []u8)
UI_COLS :: 32
UI_GLYPHS :: 896
UI_ICONS :: UI_GLYPHS * 2
UI_WIDTH :: 24 * UI_COLS
UI_HEIGHT :: 20 * 58
#assert(int(Icon.Video) == 43)

ui_atlas: ^sdl.Texture

ui_destroy :: proc() {
	for &mark in marks {if mark != nil {sdl.DestroyTexture(mark); mark = nil}}
	if ui_atlas != nil {sdl.DestroyTexture(ui_atlas)}
	ui_atlas = nil
}

ui_load :: proc(r: ^sdl.Renderer) -> bool {
	if len(ui_coverage) != UI_ICONS + UI_WIDTH * UI_HEIGHT {return false}
	ui_destroy()
	return ui_create_atlas(r)
}

ui_create_atlas :: proc(r: ^sdl.Renderer) -> bool {
	ui_atlas = sdl.CreateTexture(r, .RGBA32, .STATIC, UI_WIDTH, UI_HEIGHT)
	if ui_atlas == nil {return false}
	pixels := make([][4]u8, UI_WIDTH * UI_HEIGHT)
	defer delete(pixels)
	for coverage, i in ui_coverage[UI_ICONS:] {
		pixels[i] = {255, 255, 255, coverage}
	}
	if !sdl.UpdateTexture(ui_atlas, nil, raw_data(pixels), UI_WIDTH * 4) ||
	   !sdl.SetTextureBlendMode(ui_atlas, sdl.BLENDMODE_BLEND) ||
	   !sdl.SetTextureScaleMode(ui_atlas, .LINEAR) {
		sdl.DestroyTexture(ui_atlas); ui_atlas = nil
		return false
	}
	return true
}

@(private = "file")
glyph_index :: proc(c: rune, bold: bool) -> int {
	base := bold ? UI_GLYPHS : 0
	switch {
	case c >= 32 && c < 128:
		return base + int(c) - 32
	case c >= 160 && c < 384:
		return base + 96 + int(c) - 160
	case c >= 0x370 && c < 0x530:
		return base + 320 + int(c) - 0x370
	case c >= 0x2000 && c < 0x2080:
		return base + 768 + int(c) - 0x2000
	}
	return base + int('?') - 32
}

ui_width :: proc(label: string, bold := false) -> int {
	width := 0
	for c in label {width += int(ui_coverage[glyph_index(c, bold)])}
	return width
}

@(private = "file")
ui_tile :: proc(r: ^sdl.Renderer, x, y, index, width, height: int) {
	src := sdl.FRect{f32(index % UI_COLS * 24), f32(index / UI_COLS * 20), f32(width), f32(height)}
	dst := sdl.FRect{f32(x), f32(y), src.w, src.h}
	sdl.RenderTexture(r, ui_atlas, &src, &dst)
}

ui_text :: proc(
	r: ^sdl.Renderer,
	x, y: int,
	label: string,
	color: int,
	bold := false,
	limit := 4096,
) {
	if limit <= 0 || ui_atlas == nil {return}
	rgb := theme_color(color)
	sdl.SetTextureColorMod(ui_atlas, u8(rgb >> 16), u8(rgb >> 8), u8(rgb))
	budget := limit
	truncated := false
	for c in label {
		budget -= int(ui_coverage[glyph_index(c, bold)])
		if budget < 0 {truncated = true; break}
	}
	dots := glyph_index('…', bold)
	budget = limit
	if truncated {
		budget -= int(ui_coverage[dots])
		if budget < 0 {return}
	}
	offset := 0
	for c in label {
		index := glyph_index(c, bold)
		width := int(ui_coverage[index])
		if offset + width > budget {break}
		if c != ' ' {ui_tile(r, x + offset - 3, y - 1, index, 24, 20)}
		offset += width
	}
	if truncated {ui_tile(r, x + offset - 3, y - 1, dots, 24, 20)}
}

icon :: proc(r: ^sdl.Renderer, x, y: int, id: Icon, color: int) {
	if ui_atlas == nil {return}
	rgb := theme_color(color)
	sdl.SetTextureColorMod(ui_atlas, u8(rgb >> 16), u8(rgb >> 8), u8(rgb))
	ui_tile(r, x, y, UI_ICONS + int(id), 16, 16)
}

// Outline follows the glyph alpha, so map detail remains visible through it.
map_icon :: proc(r: ^sdl.Renderer, x, y: int, id: Icon, color, size: int, angle := 0.0) {
	if ui_atlas == nil {return}
	i := UI_ICONS + int(id)
	src := sdl.FRect{f32(i % UI_COLS * 24), f32(i / UI_COLS * 20), 16, 16}
	dest := sdl.FRect{f32(x) - f32(size) * 0.5, f32(y) - f32(size) * 0.5, f32(size), f32(size)}
	sdl.SetTextureColorMod(ui_atlas, 14, 16, 18)
	for offset in ([4][2]f32{{-1, 0}, {0, 1}, {1, 0}, {0, -1}}) {
		shadow := dest
		shadow.x += offset.x
		shadow.y += offset.y
		sdl.RenderTextureRotated(r, ui_atlas, &src, &shadow, angle, nil, {})
	}
	rgb := theme_color(color)
	sdl.SetTextureColorMod(ui_atlas, u8(rgb >> 16), u8(rgb >> 8), u8(rgb))
	sdl.RenderTextureRotated(r, ui_atlas, &src, &dest, angle, nil, {})
}
