// SPDX-License-Identifier: MPL-2.0
package main

import sdl "vendor:sdl3"

// Map only interface tokens. Terrain and source image pixels stay untouched.
theme_color :: proc(color: int) -> int {
	if !desk.warm {return color}
	switch color {
	case Ink:
		return 0xF2EDE5
	case Soft:
		return 0xC1B7AC
	case Dim:
		return 0x92877D
	case Pane:
		return 0x292725
	case Raised:
		return 0x36312E
	case Edge:
		return 0x1B1918
	case Border:
		return 0x514943
	case Accent:
		return 0xFFBE78
	case Chosen:
		return 0x59412D
	case Gold:
		return 0x96E0ED
	}
	return color
}

appearance_key :: proc(e: sdl.KeyboardEvent) -> bool {
	if e.mod & sdl.KMOD_CTRL == {} {return false}
	#partial switch e.scancode {
	case .EQUALS:
		desk.scale = clamp(desk.scale + 1, 0, 4)
	case .MINUS:
		desk.scale = clamp(desk.scale - 1, 0, 4)
	case ._0:
		desk.scale = 0
	case .T:
		if !e.repeat {desk.warm = !desk.warm}
	case:
		return false
	}
	return true
}

// The application uses logical pixels for drawing and hit testing.
display_size :: proc(r: ^sdl.Renderer) -> (w, h: int, ok: bool) {
	rw, rh: i32
	if !sdl.GetRenderOutputSize(r, &rw, &rh) || rw <= 0 || rh <= 0 {return}
	factor := 1 + 0.25 * f32(desk.scale)
	for factor > 1 && (f32(rw) / factor < 640 || f32(rh) / factor < 600) {factor -= 0.25}
	if !sdl.SetRenderScale(r, factor, factor) {return}
	return int(f32(rw) / factor), int(f32(rh) / factor), true
}
