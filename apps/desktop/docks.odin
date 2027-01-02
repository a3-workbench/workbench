// SPDX-License-Identifier: MPL-2.0
package main

import sdl "vendor:sdl3"

Dock :: enum {
	Entities,
	Inspector,
}
Dock_Layout :: struct {
	swapped:  bool,
	detached: [Dock]bool,
}
Dock_Panel :: struct {
	window:      ^sdl.Window,
	renderer:    ^sdl.Renderer,
	atlas:       ^sdl.Texture,
	buttons:     [512]Button,
	count, x, y: int,
}
dock_panels: [Dock]Dock_Panel
drawing_detached: bool

dock_widths :: proc(d: ^Desk) -> (entities, inspector_width: int) {
	if d.full {return}
	if !d.no_left && !d.docks.detached[.Entities] && d.w >= 760 {entities = min(d.left, d.w / 3)}
	if !d.no_right &&
	   !d.docks.detached[.Inspector] &&
	   d.w >= 960 {inspector_width = min(d.right, d.w / 3)}
	return
}

dock_area :: proc(d: ^Desk, k: Dock) -> Region {
	left, right := dock_widths(d)
	w := left if k == .Entities else right
	x := d.w - w if (k == .Inspector) != d.docks.swapped else 0
	return {x, 76, w, max(1, d.h - 104)}
}

dock_header :: proc(r: ^sdl.Renderer, k: Dock, x, w: int) {
	cmd := Command.Detach_Entities if k == .Entities else Command.Detach_Inspector
	id := Icon.Maximize
	if drawing_detached {id = .Layout}
	button(r, {x + w - 38, 80, 32, 30}, id, "", cmd)
	if drawing_detached {return}
	drag := Command.Drag_Entities if k == .Entities else Command.Drag_Inspector
	if register({x, 76, w - 40, 38}, drag) || desk.action == drag {
		dialog_rect(r, x + 10, 112, w - 22, 2, Accent)
	}
}

dock_resize :: proc(r: ^sdl.Renderer, b: Region, cmd: Command) {
	if drawing_detached || b.w == 0 {return}
	x := b.x + b.w if b.x == 0 else b.x
	if register({x - 3, b.y, 6, b.h}, cmd) {dialog_rect(r, x - 1, b.y, 2, b.h, Accent)}
}

draw_docks :: proc(r: ^sdl.Renderer, v: ^Preview, frame: Region) {
	entities := dock_area(&desk, .Entities)
	info := dock_area(&desk, .Inspector)
	if entities.w > 0 {
		// The outline uses panel-local coordinates. Rebase hits once, after drawing.
		start := desk.count
		if entities.x != 0 {
			sdl.SetRenderViewport(r, &sdl.Rect{i32(entities.x), 0, i32(entities.w), i32(desk.h)})
			desk.x -= entities.x
		}
		outline(r, &v.scene, entities.w)
		if entities.x != 0 {
			sdl.SetRenderViewport(r, nil)
			desk.x += entities.x
			for &b in desk.buttons[start:desk.count] {b.box.x += entities.x}
		}
		dock_resize(r, entities, .Resize_Left)
	}
	if info.w > 0 {
		inspector(r, v, info)
		dock_resize(r, info, .Resize_Right)
	}
	if desk.prefs.minimap == 0 && (info.w == 0 || desk.h <= 665) {
		o := mini_layout(v)
		dialog_rect(r, o.box.x - 6, o.box.y - 32, o.box.w + 12, o.box.h + 38, Pane)
		overview(r, v, map_area(frame))
	}
	if desk.action == .Drag_Entities || desk.action == .Drag_Inspector {
		x := 0 if desk.x < desk.w / 2 else desk.w - 4
		dialog_rect(r, x, 76, 4, frame.h, Accent)
	}
}

dock_move :: proc() {
	#partial switch desk.action {
	case .Drag_Entities:
		desk.docks.swapped = desk.x >= desk.w / 2
	case .Drag_Inspector:
		desk.docks.swapped = desk.x < desk.w / 2
	}
}

dock_command :: proc(cmd: Command) {
	#partial switch cmd {
	case .Swap_Panels:
		desk.docks.swapped = !desk.docks.swapped
	case .Dock_All:
		desk.docks = {}
		desk.full, desk.no_left, desk.no_right = false, false, false
	case .Detach_Entities:
		desk.no_left = false
		desk.docks.detached[.Entities] = !desk.docks.detached[.Entities]
	case .Detach_Inspector:
		desk.no_right = false
		desk.docks.detached[.Inspector] = !desk.docks.detached[.Inspector]
	}
	desk.full = false
}
