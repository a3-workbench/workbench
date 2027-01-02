// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/names"
import "core:fmt"
import "core:os"
import "core:thread"
import sdl "vendor:sdl3"

main :: proc() {
	if !run() {
		if len(string(sdl.GetError())) > 0 {fmt.eprintln("SDL:", sdl.GetError())}
		os.exit(1)
	}
}

run :: proc() -> bool {
	_ = sdl.SetAppMetadata("A3 Workbench", nil, "io.github.a3_workbench.Workbench")
	if !sdl.Init({.VIDEO}) {return false}
	defer sdl.Quit()

	window := sdl.CreateWindow("A3 Workbench", 1440, 900, {.RESIZABLE, .HIGH_PIXEL_DENSITY})
	if window == nil {return false}
	defer sdl.DestroyWindow(window)
	window_icon(window)
	sdl.SetWindowMinimumSize(window, 640, 600)
	desk = Desk {
		window    = window,
		left      = 246,
		right     = 276,
		grid      = true,
		welcome   = len(os.args) == 1,
		satellite = true,
	}


	save_options :=
		len(os.args) == 1 ||
		(os.args[1] != "--smoke-test" &&
				os.args[1] != "--edit-smoke" &&
				os.args[1] != "--texture-smoke" &&
				os.args[1] != "--dialog-smoke")
	init_bindings(save_options)
	if save_options {restore_preferences()}
	if save_options {restore_mod_selection()}
	defer destroy_mod_selection()
	if save_options {load_profiles()} else {profiles = profile_parse(nil)}
	tray: ^sdl.Tray
	if save_options {tray = create_tray(window)}
	defer if tray != nil {sdl.DestroyTray(tray)}
	defer close_log()
	defer clear_messages()
	defer stop_rpt()
	renderer := create_renderer(window)
	if renderer == nil {return false}
	defer sdl.DestroyRenderer(renderer)
	defer if desk.heat.texture !=
	   nil {sdl.DestroyTexture(desk.heat.texture); desk.heat.texture = nil}
	defer clear_mod_icons()
	defer delete(gpu_altis.pixels)
	if !ui_load(renderer) {return false}
	defer ui_destroy()
	if !load_brand(renderer) {return false}
	ok := run_editor(window, renderer)
	if save_options {store_preferences()}
	return ok
}

create_renderer :: proc(window: ^sdl.Window) -> ^sdl.Renderer {
	if os.get_env("SDL_RENDER_DRIVER", context.temp_allocator) != "" {
		return sdl.CreateRenderer(window, nil)
	}
	sdl.SetHint(sdl.HINT_GPU_DRIVER, "vulkan")
	drivers := [4]cstring {
		"gpu,opengl,software",
		"gpu,opengl,software",
		"opengl,software",
		"software",
	}
	r := sdl.CreateRenderer(window, drivers[desk.prefs.driver])
	if r == nil {r = sdl.CreateRenderer(window, nil)}
	return r
}

run_editor :: proc(window: ^sdl.Window, renderer: ^sdl.Renderer) -> bool {
	if len(os.args) == 3 && (os.args[1] == "--dialog" || os.args[1] == "--dialog-smoke") {
		return run_dialog(window, renderer, os.args[2], os.args[1] == "--dialog-smoke")
	}

	if len(os.args) == 2 && os.args[1] == "--texture-smoke" {
		return texture_smoke(renderer)
	}
	addons := ""
	if len(os.args) == 1 ||
	   os.args[1][0:min(len(os.args[1]), 2)] != "--" {addons = configured_addons()}
	load_world(renderer, addons)

	defer delete(desk.heights)
	defer names.destroy(&display_names)
	defer destroy_previews()
	defer destroy_game_icons()
	defer destroy_browser()
	defer close_face()
	defer close_anim()
	defer close_import()
	defer release_scenery(&scenery)
	defer clear_island()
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
	defer close_docks()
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
	if smoke && len(view.scene.data) > 0 {prepare_island(&view, renderer, true)}
	return event_loop(&view, renderer, smoke)
}

event_loop :: proc(view: ^Preview, renderer: ^sdl.Renderer, smoke: bool) -> bool {
	closing := false
	for {
		observe_status(view)
		// Only keep the event loop awake if this frame requested more scene work.
		previous_stamp := scenery.stamp
		if !draw_preview(view, renderer) {return false}
		if smoke && view.mod.active {return mod_smoke(view, renderer)}
		if smoke && view.model.active {return model_smoke(view, renderer)}
		if smoke {return map_smoke(view, renderer)}
		refresh_docks(view)
		free_all(context.temp_allocator)
		event: sdl.Event
		if scenery.gpu.pending && scenery.stamp != previous_stamp {
			// Yield while the workers read archives. Input still wakes us immediately.
			if !sdl.WaitEventTimeout(&event, 4) {continue}
		} else if scenery.worker != nil {
			if thread.is_done(scenery.worker) {finish_scenery(&scenery); continue}
			if !sdl.WaitEventTimeout(&event, 40) {continue}
		} else if !sdl.WaitEventTimeout(
			&event,
			25 if island_worker != nil || view.mod.job.running || anim_editor.playing || importer.worker != nil || (browser.active && browser.classes && browser.worker != nil) else (250 if rpt_active() else 1000),
		) {continue}
		// Merge motion only within a continuous drag. Never consume a click or key.
		if event.type == .MOUSE_MOTION {
			next: sdl.Event
			for _ in 0 ..< 128 {
				if sdl.PeepEvents(&next, 1, .PEEKEVENT, .FIRST, .LAST) != 1 ||
				   next.type != .MOUSE_MOTION ||
				   event.motion.windowID != next.motion.windowID {break}
				if !sdl.PollEvent(&next) {break}
				event.motion.x = next.motion.x; event.motion.y = next.motion.y
				event.motion.xrel += next.motion.xrel; event.motion.yrel += next.motion.yrel
			}
		}
		if path, handled := picker_result(&event); handled {
			if mod_selector.picking {mod_folder_result(path); delete(path); continue}
			if view.review.active {delete(path); continue}
			if choosing_play_mod() {
				if path != "" {launch_scenario(view, path); delete(path)}
				continue
			}
			if browser.picking {browser.picking = false; if path != "" {browse_directory(path); delete(path)}; continue}
			if path != "" {
				if face_editor.active {face_pick(path)} else if choosing_folder() {set_game_folder(renderer, path)} else if creating_mission() {
					create_mission(view, path)
				} else {
					open_document(view, renderer, path)
				}
				delete(path)
			}
			continue
		}
		if dock_event(view, &event) {continue}
		if review_event(view, renderer, &event) {closing = false; continue}
		if mod_selector_event(&event) {continue}
		if binding_event(&event) {continue}
		fallback_text(&event)
		if shell_event(view, renderer, &event) {continue}
		if project_event(view, renderer, &event) {continue}
		#partial switch event.type {
		case .QUIT, .WINDOW_CLOSE_REQUESTED:
			if closing ||
			   !(map_dirty(view.scene) ||
					   view.texture_dirty ||
					   face_editor.dirty ||
					   script_dirty()) {return true}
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
