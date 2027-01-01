// SPDX-License-Identifier: MPL-2.0
package main

import sdl "vendor:sdl3"

logo_pixels := #load("art/brand256.rgba", []u8)
logo_small := #load("art/brand24.rgba", []u8)
logo_large := #load("art/brand48.rgba", []u8)
marks: [2]^sdl.Texture

load_brand :: proc(r: ^sdl.Renderer) -> bool {
	for pixels, i in ([][]u8{logo_small, logo_large}) {
		n := i32(24 * (1 + i))
		marks[i] = sdl.CreateTexture(r, .RGBA32, .STATIC, n, n)
		if marks[i] == nil ||
		   !sdl.UpdateTexture(marks[i], nil, raw_data(pixels), n * 4) ||
		   !sdl.SetTextureBlendMode(marks[i], sdl.BLENDMODE_BLEND) ||
		   !sdl.SetTextureScaleMode(marks[i], .LINEAR) {return false}
	}
	return true
}

window_icon :: proc(window: ^sdl.Window) {
	surface := sdl.CreateSurfaceFrom(256, 256, .RGBA32, raw_data(logo_pixels), 1024)
	if surface != nil {
		sdl.SetWindowIcon(window, surface)
		sdl.DestroySurface(surface)
	}
}

brand :: proc(r: ^sdl.Renderer, x, y: int) {
	dest := sdl.FRect{f32(x), f32(y - 3), 24, 24}
	sdl.RenderTexture(r, marks[1 if desk.scale > 0 else 0], nil, &dest)
}
