// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/toolchain"
import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Mod_View :: struct {
	active, terrain: bool,
	format_until:    u64,
	job:             toolchain.Job,
	action, tool:    string,
	scroll:          int,
}

destroy_mod :: proc(m: ^Mod_View) {
	toolchain.destroy_job(&m.job)
	delete(m.tool)
	m^ = {}
}

open_mod :: proc(v: ^Preview, root: string) -> bool {
	if !toolchain.valid_workspace(root) {
		v.status = "Choose a folder containing .hemtt/project.toml."
		return false
	}
	name := strings.clone(root)
	destroy_preview(v)
	v.path = name
	v.mod.active = true
	v.mod.terrain = os.is_file(fmt.tprintf("%s/source/heightmap.asc", name))
	v.mod.tool = strings.clone(toolchain.find_hemtt())
	v.scene.selected = -1
	desk.welcome = false
	return true
}

mod_boxes :: proc() -> [9]Region {
	return {
		{10, 40, 80, 31},
		{104, 40, 84, 31},
		{192, 40, 80, 31},
		{276, 40, 95, 31},
		{375, 40, 80, 31},
		{459, 40, 103, 31},
		{566, 40, 70, 31},
		{desk.w - 88, 3, 78, 30},
		{desk.w - 196, 3, 104, 30},
	}
}

mod_enabled :: proc(m: ^Mod_View, i: int) -> bool {
	switch i {
	case 4:
		return m.job.running
	case 5:
		return len(m.job.log) > 0
	}
	return !m.job.running
}

mod_click :: proc(v: ^Preview, index: int) {
	m := &v.mod
	if !mod_enabled(m, index) {return}
	if index != 8 {m.format_until = 0}
	v.status = ""
	switch index {
	case 0:
		choose_file(desk.window)
	case 1, 2, 3:
		actions := [3]string{"check", "build", "release"}
		m.action = actions[index - 1]
		m.scroll = 0
		_ = toolchain.start(&m.job, m.tool, m.action, v.path)
	case 4:
		toolchain.cancel(&m.job)
	case 5:
		if sdl.SetClipboardText(
			strings.clone_to_cstring(string(m.job.log[:]), context.temp_allocator),
		) {
			v.status = "Copied output."
		} else {v.status = "Cannot copy output."}
	case 8:
		if m.format_until == 0 || sdl.GetTicks() >= m.format_until {
			m.format_until = sdl.GetTicks() + 6000
			notify(.Warning, "Formatting edits source files in place. Click Apply to continue.")
			return
		}
		m.format_until = 0
		m.action = "format"
		m.scroll = 0
		_ = toolchain.start(&m.job, m.tool, m.action, v.path)
	case 7:
		launch_mod(v)
	case 6:
		destroy_preview(v)
		v.scene = Mission_Map {
			selected = -1,
			zoom     = 1,
			origin   = {15360, 15360},
			center   = {15360, 15360},
			span     = {22000, 22000},
		}
		desk.mode = .Map_View
		desk.welcome = true
	}
}

mod_event :: proc(v: ^Preview, r: ^sdl.Renderer, e: ^sdl.Event) {
	m := &v.mod
	#partial switch e.type {
	case .KEY_DOWN:
		#partial switch e.key.scancode {
		case .O:
			if e.key.mod & sdl.KMOD_CTRL != {} {mod_click(v, 0)}
		case .ESCAPE:
			mod_click(v, 6)
		case .END:
			m.scroll = 0
		case .PAGEUP:
			m.scroll += 10
		case .PAGEDOWN:
			m.scroll -= 10
		}
	case .MOUSE_WHEEL:
		delta := e.wheel.y
		if e.wheel.direction == .FLIPPED {delta = -delta}
		m.scroll += int(delta * 3)
	case .MOUSE_BUTTON_DOWN, .MOUSE_MOTION:
		if !sdl.ConvertEventToRenderCoordinates(r, e) {return}
		if e.type == .MOUSE_MOTION {
			desk.x, desk.y = int(e.motion.x), int(e.motion.y)
		} else if e.button.button == sdl.BUTTON_LEFT {
			desk.x, desk.y = int(e.button.x), int(e.button.y)
			for b, i in mod_boxes() {
				if inside(b) {mod_click(v, i); return}
			}
		}
	}
}

// Smoke mode never executes project code.
mod_smoke :: proc(v: ^Preview, r: ^sdl.Renderer) -> bool {
	return v.mod.active && v.mod.action == "" && !v.mod.job.running && draw_preview(v, r)
}
