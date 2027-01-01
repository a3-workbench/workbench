// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

main :: proc() {
	if !run() {
		if len(string(sdl.GetError())) > 0 {fmt.eprintln("SDL:", sdl.GetError())}
		os.exit(1)
	}
}

run :: proc() -> bool {
	if !sdl.Init({.VIDEO}) {return false}
	defer sdl.Quit()

	window := sdl.CreateWindow("A3 Workbench", 800, 500, {.RESIZABLE, .HIGH_PIXEL_DENSITY})
	if window == nil {return false}
	defer sdl.DestroyWindow(window)
	renderer := sdl.CreateRenderer(window, nil)
	if renderer == nil {return false}
	defer sdl.DestroyRenderer(renderer)

	view := Preview {
		zoom   = 1,
		status = "Drop a PAA texture, mission folder or addon here.",
	}
	defer {
		if view.texture != nil {sdl.DestroyTexture(view.texture)}
	}
	smoke := len(os.args) >= 2 && os.args[1] == "--smoke-test"
	if len(os.args) > 1 && !smoke {
		open_path(&view, renderer, os.args[1])
	}
	if smoke && len(os.args) == 3 && !open_path(&view, renderer, os.args[2]) {
		fmt.eprintln(view.status)
		return false
	}
	for {
		if !draw_preview(view, renderer) {return false}
		if smoke {return true}
		free_all(context.temp_allocator)
		event: sdl.Event
		if !sdl.WaitEvent(&event) {return false}
		#partial switch event.type {
		case .QUIT, .WINDOW_CLOSE_REQUESTED:
			return true
		case .DROP_FILE:
			open_path(&view, renderer, string(event.drop.data))
		case .MOUSE_WHEEL:
			y := event.wheel.y
			if event.wheel.direction == .FLIPPED {y = -y}
			view.zoom = clamp(view.zoom * (1 + 0.15 * clamp(y, -3, 3)), 0.1, 32)
		case .MOUSE_BUTTON_DOWN:
			if event.button.clicks == 2 {view.zoom = 1}
		}
	}
}
