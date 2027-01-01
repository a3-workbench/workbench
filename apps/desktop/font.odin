// SPDX-License-Identifier: MPL-2.0
package main

import sdl "vendor:sdl3"

// Shared by the two editor modes for the lifetime of the SDL renderer.
font_atlas: ^sdl.Texture

load_font :: proc(r: ^sdl.Renderer) -> bool {
	coverage :: #load("font/ascii.gray", []u8)
	width :: 95 * 8
	if len(coverage) != width * 16 {return false}
	pixels: [width * 16][4]u8
	for alpha, i in coverage {pixels[i] = {255, 255, 255, alpha}}
	font_atlas = sdl.CreateTexture(r, .RGBA32, .STATIC, width, 16)
	if font_atlas == nil {return false}
	if !sdl.UpdateTexture(font_atlas, nil, &pixels, width * 4) ||
	   !sdl.SetTextureBlendMode(font_atlas, sdl.BLENDMODE_BLEND) {
		sdl.DestroyTexture(font_atlas)
		return false
	}
	return true
}

dialog_text :: proc(r: ^sdl.Renderer, x, y: int, label: string, color := D_Text, limit := 96) {
	sdl.SetTextureColorMod(font_atlas, u8(color >> 16), u8(color >> 8), u8(color))
	dst := sdl.FRect{f32(x), f32(y - 4), 8, 16}
	remaining := limit
	for ch in label {
		if remaining <= 0 {break}
		glyph := ch if ch >= 32 && ch <= 126 else '?'
		src := sdl.FRect{f32((glyph - 32) * 8), 0, 8, 16}
		sdl.RenderTexture(r, font_atlas, &src, &dst)
		dst.x += 8
		remaining -= 1
	}
}
