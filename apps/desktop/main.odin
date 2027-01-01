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
	if !load_font(renderer) {return false}
	defer sdl.DestroyTexture(font_atlas)

	if len(os.args) == 3 && (os.args[1] == "--dialog" || os.args[1] == "--dialog-smoke") {
		return run_dialog(window, renderer, os.args[2], os.args[1] == "--dialog-smoke")
	}

	if len(os.args) == 2 && os.args[1] == "--texture-smoke" {
		return texture_smoke(renderer)
	}
	view := Preview {
		zoom   = 1,
		status = "Drop a PNG, PAA, mission folder or addon here.",
	}
	defer destroy_preview(&view)
	smoke := len(os.args) >= 2 && os.args[1] == "--smoke-test"
	if len(os.args) > 1 && !smoke {
		open_path(&view, renderer, os.args[1])
	}
	if smoke && len(os.args) == 3 && !open_path(&view, renderer, os.args[2]) {
		fmt.eprintln(view.status)
		return false
	}
	if smoke &&
	   view.scene.data != nil &&
	   len(view.scene.points) > 0 &&
	   !map_smoke(&view, renderer) {return false}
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
		case .MOUSE_WHEEL,
		     .MOUSE_BUTTON_DOWN,
		     .MOUSE_BUTTON_UP,
		     .MOUSE_MOTION,
		     .KEY_DOWN,
		     .WINDOW_FOCUS_LOST:
			preview_event(&view, renderer, &event)
		}
	}
}
