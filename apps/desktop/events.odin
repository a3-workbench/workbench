// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "../../core/mission"
import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

input_event :: proc(v: ^Preview, e: ^sdl.Event) {
	target := &desk.search if desk.typing == .Search else &desk.query
	if desk.typing == .Search {desk.scroll = 0}
	if e.type == .TEXT_INPUT {
		for ch in string(e.text.text) {
			if ch >= 32 && ch < 127 && len(target^) < 64 {
				n := len(target^)
				offset := 64 if desk.typing == .Search else 0
				desk.buffer[offset + n] = u8(ch)
				target^ = string(desk.buffer[offset:offset + n + 1])
			}
		}
		desk.choice = 0
		return
	}
	#partial switch e.key.scancode {
	case .BACKSPACE:
		if len(target^) > 0 {target^ = target^[:len(target^) - 1]}; desk.choice = 0
	case .ESCAPE:
		target^ = ""; v.status = ""; stop_input()
	case .DOWN:
		desk.choice += 1
	case .UP:
		desk.choice -= 1
	case .RETURN:
		if desk.typing == .Coordinate {
			m := &v.scene
			val, ok := mission.number(desk.query)
			if !ok ||
			   abs(val) > 1e8 ||
			   m.selected < 0 {v.status = "Enter a valid coordinate."; return}
			p := &m.points[m.selected]
			before := p.position
			p.position[desk.axis] = val
			history.remember(&m.history, {m.selected, before, p.position})
			refresh_bounds(m)
			stop_input()
			v.status = ""
		} else if (desk.typing == .Palette || desk.typing == .Props) && desk.count > 0 {
			choice := desk.choice
			if desk.typing == .Props {choice -= prop_first}
			b := desk.buttons[clamp(choice, 0, desk.count - 1)]
			execute(v, b.cmd, b.arg)
		} else {stop_input()}
	}
}

desk_key :: proc(v: ^Preview, e: ^sdl.Event) {
	if desk.settings && profile_draft.slot != 0 {profile_key(e); return}
	if environment_open {if e.type == .KEY_DOWN && e.key.scancode == .ESCAPE {environment_open = false}; return}
	if desk.settings {if e.type == .KEY_DOWN && e.key.scancode == .ESCAPE {desk.settings = false}; return}
	if desk.typing != .None {input_event(v, e); return}
	if e.type != .KEY_DOWN {return}
	if e.key.mod & sdl.KMOD_ALT != {} && e.key.scancode >= ._1 && e.key.scancode <= ._4 {
		if e.key.mod & (sdl.KMOD_CTRL | sdl.KMOD_SHIFT | sdl.KMOD_GUI) != {} {return}
		if !e.key.repeat {execute(v, .Layout_Load, int(e.key.scancode) - int(sdl.Scancode._1))}
		return
	}
	if e.key.scancode ==
	   .ESCAPE {if desk.welcome {save_setup()}; desk.menu = 0; desk.welcome = false; desk.placing = 0}
	if cmd := bound_command(e.key); cmd != .None {
		if !e.key.repeat || cmd == .Undo || cmd == .Redo {execute(v, cmd)}
		return
	}
	if desk.welcome || desk.menu != 0 {return}
	v.status = ""
	map_key(v, e.key)
	if e.key.scancode == .TAB {reveal_selection = true}
}

desk_event :: proc(v: ^Preview, r: ^sdl.Renderer, e: ^sdl.Event) {
	if !sdl.ConvertEventToRenderCoordinates(r, e) {return}
	if script_event(v, e, desk.x, desk.y) {return}
	if sculpt_event(v, e) {return}
	if attributes_event(v, e, desk.x, desk.y) {return}
	if desk.previewing {
		if e.type == .KEY_DOWN {
			if !e.key.repeat &&
			   (bound_command(e.key) == .Live_Preview || e.key.scancode == .ESCAPE) {
				desk.previewing = false
				desk.mode = desk.before_preview
				desk.camera.orbit = false
				desk.camera.pan = false
			}
			return
		}
		if e.type == .MOUSE_MOTION {desk.x = int(e.motion.x); desk.y = int(e.motion.y)}
		camera_event(v, e, {0, 0, desk.w, desk.h})
		return
	}
	if !desk.settings && !environment_open && desk.typing == .None && waypoint_event(v, e) {return}
	a := layout()
	#partial switch e.type {
	case .KEY_DOWN, .TEXT_INPUT:
		desk_key(v, e); return
	case .MOUSE_MOTION:
		desk.x = int(e.motion.x); desk.y = int(e.motion.y)
		if desk.action == .Overview {jump_overview(v); return}
		if desk.action == .Drag_Entities || desk.action == .Drag_Inspector {return}
		edge := desk.w - desk.x if desk.docks.swapped else desk.x
		if desk.action == .Resize_Left {desk.left = clamp(edge, 190, 400); return}
		if desk.action == .Resize_Right {desk.right = clamp(desk.w - edge, 250, 440); return}
	case .MOUSE_BUTTON_UP, .WINDOW_FOCUS_LOST:
		if e.type == .MOUSE_BUTTON_UP {dock_move()}
		desk.action = .None
	case .MOUSE_BUTTON_DOWN:
		if v.scene.dragging {return}
		desk.x = int(e.button.x); desk.y = int(e.button.y)
		if e.button.button == sdl.BUTTON_LEFT {
			for i := desk.count - 1; i >= 0; i -= 1 {
				b := desk.buttons[i]
				if inside(b.box) {
					execute(v, b.cmd, b.arg)
					if b.cmd == .Row && e.button.clicks == 2 {execute(v, .Attributes)}
					return
				}
			}
		}
		if desk.settings || environment_open {return}
		if desk.menu != 0 || desk.typing != .None || desk.welcome {
			desk.welcome = false; stop_input(); return
		}
		v.status = ""
		if e.button.button == sdl.BUTTON_LEFT && place_pointer(v, a) {return}
	case .MOUSE_WHEEL:
		if desk.settings || environment_open {return}
		if desk.typing == .Props || desk.typing == .Palette {
			desk.choice -= int(e.wheel.y)
			return
		}
		desk.x = int(e.wheel.mouse_x); desk.y = int(e.wheel.mouse_y)
		if inside(dock_area(&desk, .Entities)) &&
		   desk.typing != .Palette {desk.scroll = max(0, desk.scroll - int(e.wheel.y * 3)); return}
	}
	if desk.settings || environment_open {return}
	if v.scene.dragging && e.type == .MOUSE_MOTION {defer follow_drag(&v.scene)}
	if v.scene.from_camera {camera_drag(&v.scene, e, camera_area(a)); return}
	if desk.typing == .Props || desk.typing == .Palette || desk.menu != 0 || desk.welcome {return}
	if !v.scene.dragging && !v.scene.pan && camera_event(v, e, camera_area(a)) {return}
	if desk.mode != .Relief ||
	   v.scene.dragging ||
	   v.scene.pan {map_pointer(&v.scene, e, map_area(a))}
}

open_document :: proc(v: ^Preview, r: ^sdl.Renderer, path: string) {
	if strings.equal_fold(os.ext(path), ".a3graph") {open_graph(v, path); return}
	if script_open() {v.status = "Choose an .a3graph file."; return}
	if rpt_path(path) {open_rpt(path); return}
	if len(v.scene.data) > 0 &&
	   !altis(v) &&
	   world_name(v.path) != "" &&
	   !os.is_file(fmt.tprintf("%s/map_altis.pbo", path)) {
		ext := os.ext(path)
		if strings.equal_fold(ext, ".wrp") ||
		   strings.equal_fold(ext, ".pbo") ||
		   os.is_dir(path) &&
			   (os.is_dir(fmt.tprintf("%s/addons", path)) ||
					   os.is_dir(fmt.tprintf("%s/Addons", path)) ||
					   strings.equal_fold(os.base(path), "addons")) {
			if sculpt.active {v.status = "Finish the terrain brush before changing worlds."; return}
			start_island(v, world_name(v.path), path)
			return
		}
	}
	if os.is_file(fmt.tprintf("%s/map_altis.pbo", path)) {
		load_world(r, path)
		desk.satellite = island_map(v).size > 0
		desk.welcome = false
		v.status =
			"Loaded game archives" if desk.background != nil else "Could not open the Altis archives."
		return
	}
	if map_dirty(v.scene) || v.texture_dirty || script_dirty() {
		v.status = "Export your edits or reset before opening another file."
		return
	}
	if len(path) >= 9 && path[len(path) - 9:] == ".a3dialog" {
		close_docks()
		sdl.SetRenderScale(r, 1, 1)
		run_dialog(desk.window, r, path, false)
		sdl.SetRenderLogicalPresentation(r, 0, 0, .DISABLED)
		sdl.SetWindowTitle(desk.window, "A3 Workbench")
		return
	}
	if strings.equal_fold(os.ext(path), ".obj") || strings.equal_fold(os.ext(path), ".fbx") {
		if v.mod.job.running {v.status = "Stop the active build before importing."; return}
		stop_input(); open_import(v, path); return
	}
	stop_input(); open_path(v, r, path)
}
