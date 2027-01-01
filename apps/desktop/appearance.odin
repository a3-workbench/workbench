// SPDX-License-Identifier: MPL-2.0
package main

import sdl "vendor:sdl3"


appearance_key :: proc(e: sdl.KeyboardEvent) -> bool {
	if e.mod & (sdl.KMOD_ALT | sdl.KMOD_GUI) != {} || e.mod & sdl.KMOD_CTRL == {} {return false}
	#partial switch e.scancode {
	case .EQUALS:
		desk.scale = clamp(desk.scale + 1, 0, 4)
	case .MINUS:
		desk.scale = clamp(desk.scale - 1, 0, 4)
	case ._0:
		desk.scale = 0
	case .T:
		if !e.repeat {cycle_theme()}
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
