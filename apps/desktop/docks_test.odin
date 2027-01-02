// SPDX-License-Identifier: MPL-2.0
package main

import "core:os"
import "core:testing"
import sdl "vendor:sdl3"

@(test)
docked_geometry :: proc(t: ^testing.T) {
	old := desk
	defer {desk = old}
	desk = {
		w     = 1440,
		h     = 900,
		left  = 240,
		right = 320,
		mode  = .Split,
	}
	v: Preview
	v.scene.origin = {100, 100}
	v.scene.span = {200, 200}
	for _ in 0 ..< 2 {
		a := layout()
		box := dock_area(&desk, .Inspector)
		testing.expect(t, box.w == 320 && a.w == 880)
		testing.expect(t, box.x == 0 if desk.docks.swapped else box.x == 1120)
		mini := mini_layout(&v)
		testing.expect(t, mini.box.x > box.x && mini.box.x + mini.box.w < box.x + box.w)
		desk.x, desk.y = mini.box.x + mini.box.w / 2, mini.box.y + mini.box.h / 2
		execute(&v, .Overview)
		testing.expect(t, desk.action == .Overview && desk.camera.center == v.scene.origin)
		execute(&v, .Swap_Panels)
	}
	desk.action = .Drag_Inspector
	desk.x = 10
	dock_move()
	testing.expect(t, desk.docks.swapped)
	execute(&v, .Detach_Inspector)
	testing.expect(t, layout().x == 0 && mini_layout(&v).box.w > 0)
	overlay := mini_layout(&v)
	testing.expect(t, overlay.scale > 0)
	desk.x = overlay.box.x + overlay.box.w * 3 / 4
	desk.y = overlay.box.y + overlay.box.h / 4
	execute(&v, .Overview)
	testing.expect(t, desk.camera.center.x > 100 && desk.camera.center.y > 100)
	set := profile_parse(nil)
	set[2] = snapshot_profile(&desk, "Overview")
	data := profile_bytes(set)
	testing.expect(t, profile_parse(data[:]) == set)
	execute(&v, .Dock_All)
	testing.expect(t, desk.docks == Dock_Layout{})
}

@(test)
native_panel_events :: proc(t: ^testing.T) {
	if os.get_env("A3WB_DOCK_TEST", context.temp_allocator) == "" {return}
	old := desk
	defer {desk = old}
	if !sdl.Init({.VIDEO}) {testing.expect(t, false); return}
	defer sdl.Quit()
	main_win := sdl.CreateWindow("Workbench", 1440, 900, {.HIDDEN})
	if main_win == nil {testing.expect(t, false); return}
	defer sdl.DestroyWindow(main_win)
	desk = {
		window = main_win,
		w      = 1440,
		h      = 900,
		left   = 240,
		right  = 320,
		mode   = .Map_View,
	}
	v: Preview
	defer destroy_preview(&v)
	src := #load("../../core/project/starter.sqm")
	data := make([]u8, len(src))
	copy(data, src)
	if !open_data(&v, "Demo.Altis/mission.sqm", data) {testing.expect(t, false); return}
	defer close_docks()
	execute(&v, .Detach_Entities)
	execute(&v, .Detach_Inspector)
	refresh_docks(&v)
	list := &dock_panels[.Entities]
	info := &dock_panels[.Inspector]
	if list.window == nil ||
	   info.window == nil {testing.expect(t, false, string(sdl.GetError())); return}
	testing.expect(t, desk.count == 0 && desk.w == 1440)
	ev: sdl.Event
	ev.button.type = .MOUSE_BUTTON_DOWN
	ev.button.windowID = sdl.GetWindowID(list.window)
	ev.button.button = sdl.BUTTON_LEFT
	for b in list.buttons[:list.count] {
		if b.cmd != .Row {continue}
		ev.button.x = f32(b.box.x + 10)
		ev.button.y = f32(b.box.y - 76 + 10)
		testing.expect(t, dock_event(&v, &ev))
		break
	}
	testing.expect(t, v.scene.selected == 0)
	refresh_docks(&v)
	ev = {}
	ev.window.type = .WINDOW_CLOSE_REQUESTED
	ev.window.windowID = sdl.GetWindowID(list.window)
	testing.expect(t, dock_event(&v, &ev))
	refresh_docks(&v)
	testing.expect(t, list.window == nil && info.window != nil && layout().x == 240)
	ev.window.windowID = sdl.GetWindowID(main_win)
	testing.expect(t, !dock_event(&v, &ev))
}
