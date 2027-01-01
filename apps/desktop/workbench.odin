// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Ink :: 0xE4E7EA
Soft :: 0xA3ADB6
Dim :: 0x76828D
Pane :: 0x22272D
Raised :: 0x2B3139
Edge :: 0x14181D
Border :: 0x394049
Accent :: 0x7DDFC1
Chosen :: 0x264941
Gold :: 0xFFD280

Region :: struct {
	x, y, w, h: int,
}
Command :: enum {
	None,
	Open,
	Save,
	Undo,
	Redo,
	Select,
	Move,
	Fit,
	Focus,
	Grid,
	Satellite,
	Snap,
	Left,
	Right,
	Zoom_In,
	Zoom_Out,
	Search,
	Palette,
	Close,
	Row,
	Adjust,
	Menu,
	Full,
	Overview,
	Help,
	Map_View,
	Relief,
	Split,
	Resize_Left,
	Resize_Right,
	Copy_Position,
	Coordinate,
	Theme,
	Scale_Up,
	Scale_Down,
	Scale_Reset,
}
Button :: struct {
	box: Region,
	cmd: Command,
	arg: int,
}
Desk :: struct {
	warm:                                                          bool,
	scale:                                                         int,
	window:                                                        ^sdl.Window,
	w, h, x, y, left, right, scroll:                               int,
	grid, move, snap, satellite, no_left, no_right, full, welcome: bool,
	search, query:                                                 string,
	buffer:                                                        [128]u8,
	typing:                                                        Command,
	menu, choice, axis:                                            int,
	action:                                                        Command,
	buttons:                                                       [512]Button,
	count:                                                         int,
	background:                                                    ^sdl.Texture,
	heights:                                                       []f32,
	camera:                                                        Orbit,
	mode:                                                          Command,
}
desk: Desk

inside :: proc(b: Region) -> bool {
	return desk.x >= b.x && desk.x < b.x + b.w && desk.y >= b.y && desk.y < b.y + b.h
}

register :: proc(b: Region, cmd: Command, arg := 0) -> bool {
	if desk.count < len(desk.buttons) {
		desk.buttons[desk.count] = {b, cmd, arg}
		desk.count += 1
	}
	return inside(b)
}

layout :: proc() -> Region {
	left := 0 if desk.no_left || desk.full || desk.w < 760 else min(desk.left, desk.w / 3)
	right := 0 if desk.no_right || desk.full || desk.w < 960 else min(desk.right, desk.w / 3)
	return {left, 76, desk.w - left - right, max(1, desk.h - 104)}
}

button :: proc(
	r: ^sdl.Renderer,
	b: Region,
	id: Icon,
	title: string,
	cmd: Command,
	active := false,
	enabled := true,
	arg := 0,
) {
	hover := enabled && register(b, cmd, arg)
	color := Accent if active else (Ink if enabled else Dim)
	if hover || active {
		dialog_rect(r, b.x, b.y, b.w, b.h, Chosen if active else Border)
		if active {dialog_rect(r, b.x, b.y + b.h - 2, b.w, 2, Accent)}
	}
	icon(r, b.x + 8, b.y + (b.h - 16) / 2, id, color)
	if title != "" {ui_text(r, b.x + 31, b.y + (b.h - 18) / 2, title, color)}
}

brand :: proc(r: ^sdl.Renderer, x, y: int) {
	for j in 0 ..< 18 {
		dialog_rect(r, x + 8 - j / 2, y + j, 4, 1, Accent)
		if j > 3 {dialog_rect(r, x + 10 + j / 2, y + j, 4, 1, Accent)}
		if j > 11 {dialog_rect(r, x + 9, y + j, 3, 1, Ink)}
	}
}

toolbar :: proc(r: ^sdl.Renderer, v: ^Preview) {
	w := desk.w
	m := &v.scene
	dialog_rect(r, 0, 0, w, 36, Edge)
	brand(r, 13, 8)
	ui_text(r, 46, 9, "A3 Workbench", Ink, true)
	for title, i in ([]string{"File", "Edit", "View", "Help"}) {
		b := Region{162 + i * 53, 3, 52, 30}
		if register(b, .Menu, i + 1) ||
		   desk.menu == i + 1 {dialog_rect(r, b.x, b.y, b.w, b.h, Raised)}
		ui_text(r, b.x + 10, 9, title, Ink)
	}
	if w > 880 {
		name := os.base(os.dir(v.path))
		if v.path == "" {name = "Mission editor"}
		name, _ = strings.replace_all(name, "%20", " ", context.temp_allocator)
		mid := min(w - 650, ui_width(name))
		ui_text(r, max(396, (w - mid) / 2), 9, name, Soft, false, mid)
	}
	if w > 610 {
		b := Region{w - 219, 5, 207, 26}
		dialog_rect(r, b.x, b.y, b.w, b.h, Border if register(b, .Palette) else Raised)
		icon(r, b.x + 8, 10, .Search, Soft)
		ui_text(r, b.x + 33, 9, "Commands", Ink)
		ui_text(r, w - 74, 9, "Ctrl K", Soft)
	}
	dialog_rect(r, 0, 36, w, 39, Pane)
	dialog_rect(r, 0, 75, w, 1, Edge)
	button(r, {7, 40, 32, 31}, .Folder, "", .Open)
	button(r, {41, 40, 106, 31}, .Save, "Save copy", .Save, false, map_dirty(m^))
	button(r, {157, 40, 32, 31}, .Undo, "", .Undo, false, m.history.cursor > 0)
	button(r, {190, 40, 32, 31}, .Redo, "", .Redo, false, m.history.cursor < len(m.history.moves))
	button(r, {235, 40, 83, 31}, .Pointer, "Select", .Select, !desk.move)
	button(r, {319, 40, 78, 31}, .Move, "Move", .Move, desk.move)
	if w > 700 {
		button(r, {412, 40, 86, 31}, .Magnet, "1 m", .Snap, desk.snap)
		button(r, {499, 40, 75, 31}, .Grid, "Grid", .Grid, desk.grid)
	}
	if w > 910 {
		button(
			r,
			{578, 40, 104, 31},
			.Globe,
			"Satellite",
			.Satellite,
			desk.satellite && desk.background != nil,
			desk.background != nil && altis(v),
		)
		button(r, {694, 40, 70, 31}, .Maximize, "Fit", .Fit)
		button(r, {764, 40, 84, 31}, .Focus, "Focus", .Focus, false, m.selected >= 0)
	}
	if w > 1160 && len(desk.heights) > 0 && altis(v) {
		button(
			r,
			{862, 40, 64, 31},
			.Map,
			"2D",
			.Map_View,
			desk.mode != .Relief && desk.mode != .Split,
		)
		button(r, {928, 40, 64, 31}, .Box, "3D", .Relief, desk.mode == .Relief)
		button(r, {994, 40, 78, 31}, .Layout, "Split", .Split, desk.mode == .Split)
	}
	if w > 1000 {
		button(r, {w - 83, 40, 32, 31}, .PanelLeft, "", .Left, !desk.no_left && !desk.full)
		button(r, {w - 45, 40, 32, 31}, .PanelRight, "", .Right, !desk.no_right && !desk.full)
	}
	if w > 1220 {button(r, {w - 123, 40, 32, 31}, .Sun, "", .Theme, desk.warm)}
	for x in ([]int{150, 227, 404}) {dialog_rect(r, x, 45, 1, 21, Border)}
}

bottom_bar :: proc(r: ^sdl.Renderer, v: ^Preview, a: Region) {
	y := desk.h - 28
	dialog_rect(r, 0, y, desk.w, 28, Edge)
	msg := v.status
	if msg == "" {
		for b in desk.buttons[:desk.count] {
			if inside(b.box) {
				for c in commands {
					if c.cmd == b.cmd {
						msg =
							c.title if c.shortcut == "" else fmt.tprintf("%s    %s", c.title, c.shortcut)
						break
					}
				}
			}
		}
	}
	if msg == "" {
		msg = "Select an entity    Middle drag to pan    Wheel to zoom"
		if desk.move {msg = "Drag to move    Esc to cancel    Arrow keys to nudge"}
		if inside(
			camera_area(layout()),
		) {msg = "Drag to orbit    Right drag to pan    Wheel to zoom"}
	}
	ui_text(r, 12, y + 5, msg, Soft, false, max(0, desk.w - 330))
	if desk.w > 650 {
		m := v.scene
		scale := map_scale(&m, a.w, a.h)
		pos := m.center + [2]f64{f64(desk.x - a.x - a.w / 2), f64(a.y + a.h / 2 - desk.y)} / scale
		if inside(a) && desk.mode != .Relief {
			ui_text(r, desk.w - 310, y + 5, fmt.tprintf("E  %.1f     N  %.1f", pos.x, pos.y), Soft)
		}
		ui_text(
			r,
			desk.w - 104,
			y + 5,
			"Modified" if map_dirty(m) else "Saved" if v.exported != "" else "Ready",
			Gold if map_dirty(m) else Accent,
			true,
		)
	}
}
