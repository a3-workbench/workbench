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

	window := sdl.CreateWindow("A3 Workbench", 1440, 900, {.RESIZABLE, .HIGH_PIXEL_DENSITY})
	if window == nil {return false}
	defer sdl.DestroyWindow(window)
	sdl.SetWindowMinimumSize(window, 640, 600)
	renderer := sdl.CreateRenderer(window, nil)
	if renderer == nil {return false}
	defer sdl.DestroyRenderer(renderer)
	if !ui_load(renderer) {return false}
	defer ui_destroy()
	desk = Desk {
		window    = window,
		left      = 246,
		right     = 276,
		grid      = true,
		welcome   = len(os.args) == 1,
		satellite = true,
	}


	if len(os.args) == 3 && (os.args[1] == "--dialog" || os.args[1] == "--dialog-smoke") {
		return run_dialog(window, renderer, os.args[2], os.args[1] == "--dialog-smoke")
	}

	if len(os.args) == 2 && os.args[1] == "--texture-smoke" {
		return texture_smoke(renderer)
	}
	load_world(renderer)
	defer delete(desk.heights)
	defer if desk.background != nil {sdl.DestroyTexture(desk.background)}
	view := Preview {
		scene = Mission_Map {
			selected = -1,
			origin = {15360, 15360},
			center = {15360, 15360},
			span = {22000, 22000},
			zoom = 1,
		},
		zoom = 1,
	}
	defer destroy_preview(&view)
	smoke := len(os.args) >= 2 && os.args[1] == "--smoke-test"
	if len(os.args) == 3 && os.args[1] == "--edit-smoke" {
		return open_map(&view, os.args[2]) && save_smoke(&view)
	}
	if len(os.args) > 1 && !smoke {
		open_path(&view, renderer, os.args[1])
	}
	if smoke && len(os.args) == 3 && !open_path(&view, renderer, os.args[2]) {
		fmt.eprintln(view.status)
		return false
	}
	return event_loop(&view, renderer, smoke)
}

event_loop :: proc(view: ^Preview, renderer: ^sdl.Renderer, smoke: bool) -> bool {
	closing := false
	for {
		if !draw_preview(view, renderer) {return false}
		if smoke {return map_smoke(view, renderer)}
		free_all(context.temp_allocator)
		event: sdl.Event
		if !sdl.WaitEvent(&event) {return false}
		// Merge motion only within a continuous drag. Never consume a click or key.
		if event.type == .MOUSE_MOTION {
			next: sdl.Event
			for _ in 0 ..< 128 {
				if sdl.PeepEvents(&next, 1, .PEEKEVENT, .FIRST, .LAST) != 1 ||
				   next.type != .MOUSE_MOTION {break}
				if !sdl.PollEvent(&next) {break}
				event.motion.x = next.motion.x; event.motion.y = next.motion.y
				event.motion.xrel += next.motion.xrel; event.motion.yrel += next.motion.yrel
			}
		}
		if path, handled := picker_result(&event); handled {
			if path != "" {open_document(view, renderer, path); delete(path)}
			continue
		}
		#partial switch event.type {
		case .QUIT, .WINDOW_CLOSE_REQUESTED:
			if closing || !(map_dirty(view.scene) || view.texture_dirty) {return true}
			closing = true
			view.status = "Unsaved changes. Save a copy or close again to discard."
		case .DROP_FILE:
			open_document(view, renderer, string(event.drop.data))
		case .MOUSE_WHEEL,
		     .MOUSE_BUTTON_DOWN,
		     .MOUSE_BUTTON_UP,
		     .MOUSE_MOTION,
		     .KEY_DOWN,
		     .TEXT_INPUT,
		     .WINDOW_FOCUS_LOST:
			if event.type == .KEY_DOWN || event.type == .MOUSE_BUTTON_DOWN {closing = false}
			preview_event(view, renderer, &event)
		}
	}
}
