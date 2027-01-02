// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:math"
import sdl "vendor:sdl3"

brush_panel :: proc() -> Region {return {desk.w - 260, 76, 260, 322}}

draw_sculpt :: proc(r: ^sdl.Renderer, v: ^Preview) {
	p := brush_panel()
	dialog_rect(r, p.x, p.y, p.w, p.h, Pane)
	dialog_rect(r, p.x, p.y, p.w, p.h, Border, true)
	ui_text(r, p.x + 15, p.y + 13, "Terrain brush", Ink, true)
	ui_text(
		r,
		p.x + 15,
		p.y + 42,
		fmt.tprintf("%d strokes     %s", len(sculpt.strokes), world_name(v.path)),
		Soft,
		false,
		p.w - 30,
	)
	modes := [4]string{"Raise", "Lower", "Flatten", "Smooth"}
	buttons := [6]string {
		modes[sculpt.mode],
		fmt.tprintf("Radius     %d m", brush_sizes[sculpt.radius]),
		fmt.tprintf("Strength     %.2f m", brush_power[sculpt.power]),
		"Undo stroke",
		"Export terrain SQF",
		"Exit and reset preview",
	}
	for title, i in buttons {
		b := Region{p.x + 14, p.y + 73 + i * 39, p.w - 28, 33}
		dialog_rect(r, b.x, b.y, b.w, b.h, Chosen if inside(b) else Raised)
		ui_text(r, b.x + 11, b.y + 7, title, Accent if i == 4 else Ink)
		if i < 3 {icon(r, b.x + b.w - 27, b.y + 8, .Chevron, Soft)}
	}
	a := map_area(layout())
	if desk.mode == .Relief || !inside(a) || inside(p) {return}
	scale := map_scale(&v.scene, a.w, a.h)
	radius := f64(brush_sizes[sculpt.radius]) * scale
	dialog_color(r, Gold)
	sdl.SetRenderClipRect(r, &sdl.Rect{i32(a.x), i32(a.y), i32(a.w), i32(a.h)})
	for i in 0 ..< 48 {
		t := f64(i) * math.TAU / 48
		u := f64(i + 1) * math.TAU / 48
		sdl.RenderLine(
			r,
			f32(desk.x) + f32(radius * math.cos(t)),
			f32(desk.y) + f32(radius * math.sin(t)),
			f32(desk.x) + f32(radius * math.cos(u)),
			f32(desk.y) + f32(radius * math.sin(u)),
		)
	}
	sdl.SetRenderClipRect(r, nil)
}

sculpt_event :: proc(v: ^Preview, e: ^sdl.Event) -> bool {
	if !sculpt.active {return false}
	if e.type == .KEY_DOWN {
		#partial switch e.key.scancode {
		case .ESCAPE:
			reset_sculpt(); v.status = ""
		case .Z:
			if e.key.mod & sdl.KMOD_CTRL != {} {undo_sculpt()}
		case .S:
			if e.key.mod & sdl.KMOD_CTRL != {} {export_sculpt(v)}
		}
		return true
	}
	if e.type != .MOUSE_BUTTON_DOWN {return false}
	desk.x, desk.y = int(e.button.x), int(e.button.y)
	p := brush_panel()
	if inside(p) {
		if e.button.button != sdl.BUTTON_LEFT || desk.y < p.y + 73 {return true}
		row := desk.y - p.y - 73
		if row % 39 >= 33 || desk.x < p.x + 14 || desk.x >= p.x + p.w - 14 {return true}
		switch row / 39 {
		case 0:
			sculpt.mode = (sculpt.mode + 1) % 4
		case 1:
			sculpt.radius = (sculpt.radius + 1) % len(brush_sizes)
		case 2:
			sculpt.power = (sculpt.power + 1) % len(brush_power)
		case 3:
			undo_sculpt()
		case 4:
			export_sculpt(v)
		case 5:
			reset_sculpt(); v.status = ""
		}
		return true
	}
	a := layout()
	if !inside(a) {return true}
	if e.button.button != sdl.BUTTON_LEFT {return false}
	pos := point_on_map(&v.scene, map_area(a))
	if inside(camera_area(a)) {
		ok: bool
		pos, ok = terrain_hit(camera_area(a), active_heights(), desk.camera, desk.x, desk.y)
		if !ok {return true}
	}
	if len(sculpt.changes) >=
	   64000 {v.status = "Export the current strokes before continuing."; return true}
	grid := active_grid()
	radius := max(1, int(f64(brush_sizes[sculpt.radius]) / grid.step))
	if radius > 128 {v.status = "Choose a smaller brush for this grid."; return true}
	center := [2]int{int(math.round(pos.x / grid.step)), int(math.round(pos.z / grid.step))}
	start := len(sculpt.changes)
	brush(
		active_heights(),
		grid.side,
		center,
		radius,
		sculpt.mode,
		brush_power[sculpt.power],
		&sculpt.changes,
	)
	if len(sculpt.changes) >
	   start {append(&sculpt.strokes, start); scenery.ready = false; v.status = "Terrain preview changed. Ctrl+S exports SQF."}
	scenery.base.valid = false
	return true
}
