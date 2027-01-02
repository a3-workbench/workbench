// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

map_smoke :: proc(v: ^Preview, r: ^sdl.Renderer) -> bool {
	if v.sound.active {return audio_smoke(v, r)}
	m := &v.scene
	if len(m.points) == 0 {return true}
	a := layout()
	execute(v, .Row, 0)
	old := m.points[0].position
	map_key(v, sdl.KeyboardEvent{scancode = .RIGHT})
	if m.points[0].position.x != old.x + 1 || !map_dirty(m^) {return false}
	execute(v, .Undo)
	if m.points[0].position != old || map_dirty(m^) {return false}
	execute(v, .Redo)
	execute(v, .Undo)
	execute(v, .Move)
	m.center = {old.x, old.z}
	desk.x = a.x + a.w / 2; desk.y = a.y + a.h / 2
	ev: sdl.Event
	ev.type = .MOUSE_BUTTON_DOWN; ev.button.button = sdl.BUTTON_LEFT
	map_pointer(m, &ev, a)
	if !m.dragging {return false}
	desk.x += 20
	ev.type = .MOUSE_MOTION
	map_pointer(m, &ev, a)
	map_finish(m)
	if !map_dirty(m^) {return false}
	execute(v, .Undo)
	execute(v, .Fit)
	execute(v, .Palette)
	desk.query = "toggle grid"
	if !draw_preview(v, r) || desk.count != 1 || desk.buttons[0].cmd != .Grid {return false}
	ev = {}
	ev.type = .KEY_DOWN
	ev.key.scancode = .RETURN
	input_event(v, &ev)
	if desk.grid || desk.typing != .None {return false}
	execute(v, .Grid)
	execute(v, .Scale_Up)
	execute(v, .Theme)
	if !draw_preview(v, r) {return false}
	desk.prefs.theme = 0
	execute(v, .Scale_Reset)
	execute(v, .Preferences_View)
	execute(v, .Option, 1)
	if desk.prefs.theme != 1 || !draw_preview(v, r) {return false}
	execute(v, .Reset_Options)
	if !binding_smoke(v, r) {return false}
	execute(v, .Layouts)
	if !desk.settings || preference_page != 3 || !draw_preview(v, r) {return false}
	execute(v, .Layout_Load, 3)
	if desk.settings || !desk.no_right {return false}
	key: sdl.Event
	key.key.type = .KEY_DOWN
	key.key.scancode = ._1
	key.key.mod = sdl.KMOD_ALT | sdl.KMOD_CTRL
	desk_key(v, &key)
	if !desk.no_right {return false}
	key.key.mod = sdl.KMOD_ALT
	desk_key(v, &key)
	preference_page = 0
	if desk.no_right || desk.mode != .Map_View {return false}
	execute(v, .Close)
	if desk.settings || desk.prefs.theme != 0 {return false}
	execute(v, .Palette)
	desk.choice = 0
	for c in commands {
		if c.cmd == .Map_View {break}
		if c.cmd != .Palette {desk.choice += 1}
	}
	if !draw_preview(v, r) || desk.count <= desk.choice {return false}
	item := desk.buttons[desk.choice]
	if item.cmd != .Map_View || item.box.h <= 0 {return false}
	input_event(v, &ev)
	if desk.mode != .Map_View || desk.typing != .None {return false}
	if len(desk.heights) > 0 && altis(v) {
		execute(v, .Split)
		if !draw_preview(v, r) {return false}
		execute(v, .Map_View)
	}
	return m.points[0].position == old && !map_dirty(m^) && draw_preview(v, r)
}

// Work on a private copy to exercise numbered saves and conflict detection.
save_smoke :: proc(v: ^Preview) -> bool {
	if len(v.scene.points) == 0 {return false}
	root, err := os.make_directory_temp("", "workbench-map-", context.temp_allocator)
	if err != nil {return false}
	defer os.remove_all(root)
	source := fmt.tprintf("%s/mission.sqm", root)
	first := fmt.tprintf("%s/mission-edit-1.sqm", root)
	second := fmt.tprintf("%s/mission-edit-2.sqm", root)
	if os.write_entire_file(source, v.scene.data) != nil {return false}
	scratch := Preview{}
	defer destroy_preview(&scratch)
	if !open_map(&scratch, source) {return false}
	execute(&scratch, .Row, 0)
	execute(&scratch, .Coordinate, 0)
	desk.query = "123.25"
	ev: sdl.Event
	ev.type = .KEY_DOWN
	ev.key.scancode = .RETURN
	input_event(&scratch, &ev)
	if scratch.scene.points[0].position.x != 123.25 {return false}
	execute(&scratch, .Save)
	if map_dirty(scratch.scene) || !os.is_file(first) {return false}
	execute(&scratch, .Adjust, 3)
	execute(&scratch, .Save)
	if !os.is_file(second) || map_dirty(scratch.scene) {return false}
	execute(&scratch, .Undo)
	if !review_smoke(&scratch, root) {return false}
	if os.write_entire_file(source, []u8{0}) != nil {return false}
	execute(&scratch, .Save)
	if !map_dirty(scratch.scene) ||
	   os.exists(fmt.tprintf("%s/mission-edit-3.sqm", root)) {return false}
	if !open_map(&scratch, first) || scratch.scene.points[0].position.x != 123.25 {return false}
	if !open_map(&scratch, second) {return false}
	expected := v.scene.points[0].position.z + 1
	actual := scratch.scene.points[0].position.z
	return actual == expected || actual == f64(f32(expected))
}

// Exercise the dialog without touching user preferences.
binding_smoke :: proc(v: ^Preview, r: ^sdl.Renderer) -> bool {
	execute(v, .Bindings)
	if !desk.settings || preference_page != 4 || !draw_preview(v, r) {return false}
	execute(v, .Key_Search)
	key: sdl.Event
	key.type = .TEXT_INPUT
	key.text.text = "toggle grid"
	if !binding_event(&key) || binding_results().count != 1 {return false}
	key = {}
	key.type = .KEY_DOWN
	key.key.scancode = .RETURN
	if !binding_event(&key) || key_panel.capture == 0 {return false}
	idx := key_panel.capture - 1
	if commands[idx].cmd != .Grid {return false}
	key.key.scancode = .S
	key.key.mod = sdl.KMOD_CTRL
	if !binding_event(&key) || key_panel.conflict == 0 || !draw_preview(v, r) {return false}
	key.key.scancode = .ESCAPE
	if !binding_event(&key) || key_panel.capture != 0 {return false}
	execute(v, .Close)
	preference_page = 0
	next := factory_keys
	next[idx] = {.F8, true, false}
	apply_bindings(next)
	defer apply_bindings(factory_keys)
	key.key.scancode = .F8
	original := desk.grid
	desk_key(v, &key)
	if desk.grid == original || shortcut(.Grid) != "Ctrl F8" {return false}
	key.key.repeat = true
	desk_key(v, &key)
	if desk.grid == original {return false}
	key.key.repeat = false
	desk_key(v, &key)
	return desk.grid == original
}

// Simulate an independent editor moving the same entity in a private copy.
// The local history must survive a conflict, a disk choice and a local choice.
review_smoke :: proc(v: ^Preview, root: string) -> bool {
	m := &v.scene
	local := m.points[0].position
	m.points[0].position.x = 987.5
	external, ok := encode_map(m)
	m.points[0].position = local
	if !ok {return false}
	defer delete(external)
	if os.write_entire_file(v.path, transmute([]u8)external) != nil {return false}
	ours, ready := encode_map(m)
	if !ready {return false}
	defer delete(ours)
	for cmd, i in ([]Command{.Review_External, .Review_Local}) {
		execute(v, .Review_Disk)
		if !v.review.active || v.review.pending != 1 {return false}
		review_action(v, cmd, 0)
		review_action(v, .Review_Save)
		if v.review.active || !map_dirty(m^) || m.points[0].position != local {return false}
		path := fmt.tprintf("%s/mission-merged-%d.sqm", root, i + 1)
		data, err := os.read_entire_file(path, context.allocator)
		defer delete(data)
		if err != nil || string(data) != (external if i == 0 else ours) {return false}
	}
	return true
}
