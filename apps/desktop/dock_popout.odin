// SPDX-License-Identifier: MPL-2.0
package main

import sdl "vendor:sdl3"

destroy_dock :: proc(p: ^Dock_Panel) {
	if p.atlas != nil {sdl.DestroyTexture(p.atlas)}
	if p.renderer != nil {sdl.DestroyRenderer(p.renderer)}
	if p.window != nil {sdl.DestroyWindow(p.window)}
	p^ = {}
}

close_docks :: proc() {
	for &panel in dock_panels {destroy_dock(&panel)}
}

create_dock :: proc(p: ^Dock_Panel, k: Dock) -> bool {
	title: cstring = "Entities | A3 Workbench"
	if k == .Inspector {title = "Inspector | A3 Workbench"}
	p.window = sdl.CreateWindow(title, 344, 624, {.RESIZABLE, .HIGH_PIXEL_DENSITY, .HIDDEN})
	if p.window == nil {return false}
	window_icon(p.window)
	sdl.SetWindowMinimumSize(p.window, 288, 392)
	// Avoid switching GL contexts or claiming another GPU device for a list.
	p.renderer = sdl.CreateRenderer(p.window, "software")
	if p.renderer == nil {return false}
	old := ui_atlas
	ui_atlas = nil
	defer {ui_atlas = old}
	if !ui_create_atlas(p.renderer) {return false}
	p.atlas = ui_atlas
	p.x, p.y = -1, -1
	return sdl.ShowWindow(p.window)
}

dock_interactive :: proc(v: ^Preview) -> bool {
	return(
		!desk.previewing &&
		!desk.settings &&
		!desk.welcome &&
		desk.menu == 0 &&
		(desk.typing == .None || desk.typing == .Search || desk.typing == .Coordinate) &&
		!v.review.active &&
		!v.mod.active &&
		!v.model.active &&
		!v.sound.active &&
		v.texture == nil &&
		!v.scene.dragging &&
		!v.scene.pan &&
		!browser.active &&
		!face_editor.active &&
		!anim_editor.active &&
		!importer.active &&
		!sculpt.active &&
		!environment_open &&
		!attributes_open() &&
		!script_open() &&
		!project_form.active &&
		!route_editor.active \
	)
}

refresh_docks :: proc(v: ^Preview) {
	for &panel, k in dock_panels {
		if !desk.docks.detached[k] {
			if panel.window != nil {destroy_dock(&panel)}
			continue
		}
		if panel.window == nil && !create_dock(&panel, k) {
			destroy_dock(&panel)
			desk.docks.detached[k] = false
			notify(.Warning, "Could not open a separate window. Panel docked.")
			continue
		}
		if .MINIMIZED not_in sdl.GetWindowFlags(panel.window) {draw_dock(v, &panel, k)}
	}
}

// Temporarily route immediate-mode controls to this window's independent
// renderer and hit list. Shared selection and history stay in the mission.
draw_dock :: proc(v: ^Preview, p: ^Dock_Panel, k: Dock) {
	r := p.renderer
	w, h: i32
	if !sdl.GetRenderOutputSize(r, &w, &h) || w <= 0 || h <= 0 {return}
	scale := min(1 + 0.25 * f32(desk.scale), f32(w) / 280, f32(h) / 368)
	sdl.SetRenderScale(r, scale, scale)
	saved, atlas := desk, ui_atlas
	defer {
		saved.scroll = desk.scroll
		desk, ui_atlas = saved, atlas
		drawing_detached = false
	}
	desk.w, desk.h = int(f32(w) / scale), int(f32(h) / scale) + 104
	desk.x, desk.y = p.x, p.y
	desk.count = 0
	drawing_detached = true
	ui_atlas = p.atlas
	dialog_color(r, Pane)
	sdl.RenderClear(r)
	sdl.SetRenderViewport(r, &sdl.Rect{0, -76, i32(desk.w), i32(desk.h)})
	if !dock_interactive(v) {
		ui_text(r, 15, 96, "Continue in the editor", Soft)
	} else if k == .Entities {
		outline(r, &v.scene, desk.w)
	} else {
		inspector(r, v, {0, 76, desk.w, desk.h - 104})
	}
	p.count = desk.count
	copy(p.buttons[:p.count], desk.buttons[:p.count])
	sdl.SetRenderViewport(r, nil)
	sdl.RenderPresent(r)
}

dock_event :: proc(v: ^Preview, e: ^sdl.Event) -> bool {
	if e.type == .QUIT {return false}
	win := sdl.GetWindowFromEvent(e^)
	if win == desk.window {return false}
	if win == nil {return e.type == .WINDOW_CLOSE_REQUESTED}
	for &p, k in dock_panels {
		if p.window != win {continue}
		if e.type == .WINDOW_CLOSE_REQUESTED {
			desk.docks.detached[k] = false
			if dock_typing(k) {stop_input()}
			return true
		}
		if !dock_interactive(v) || !desk.docks.detached[k] {return true}
		if e.type == .KEY_DOWN || e.type == .TEXT_INPUT {
			if dock_typing(k) {fallback_text(e); input_event(v, e)
			} else if e.type == .KEY_DOWN &&
			   !e.key.repeat &&
			   e.key.scancode == .ESCAPE {dock_command(.Dock_All)}
			return true
		}
		if !sdl.ConvertEventToRenderCoordinates(p.renderer, e) {return true}
		#partial switch e.type {
		case .WINDOW_MOUSE_LEAVE:
			p.x, p.y = -1, -1
		case .MOUSE_WHEEL:
			if k == .Entities {desk.scroll = max(0, desk.scroll - int(e.wheel.y * 3))}
		case .MOUSE_MOTION:
			p.x, p.y = int(e.motion.x), int(e.motion.y) + 76
		case .MOUSE_BUTTON_DOWN:
			if e.button.button != sdl.BUTTON_LEFT {return true}
			p.x, p.y = int(e.button.x), int(e.button.y) + 76
			for i := p.count - 1; i >= 0; i -= 1 {
				b := p.buttons[i]
				box := b.box
				if p.x < box.x ||
				   p.x >= box.x + box.w ||
				   p.y < box.y ||
				   p.y >= box.y + box.h {continue}
				if b.cmd == .Row && b.arg >= len(v.scene.points) {break}
				if b.cmd == .Close {desk.search = ""}
				execute(v, b.cmd, b.arg)
				if b.cmd == .Row && e.button.clicks == 2 {execute(v, .Attributes)}
				if attributes_open() ||
				   project_form.active ||
				   desk.typing == .Props {sdl.RaiseWindow(desk.window)}
				break
			}
		}
		return true
	}
	return false
}

dock_typing :: proc(k: Dock) -> bool {
	return(
		(k == .Entities && desk.typing == .Search) ||
		(k == .Inspector && desk.typing == .Coordinate) \
	)
}

input_window :: proc() -> ^sdl.Window {
	for p, k in dock_panels {if p.window != nil && dock_typing(k) {return p.window}}
	return desk.window
}
