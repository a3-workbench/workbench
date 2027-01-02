// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Ink :: 0xE3E4E6
Soft :: 0xB4B6BA
Dim :: 0x898B90
Pane :: 0x252628
Raised :: 0x303134
Edge :: 0x18191B
Border :: 0x404145
Accent :: 0xA6C8F4
Chosen :: 0x34445A
Gold :: 0xFFBF73

Region :: struct {
	x, y, w, h: int,
}
Command :: enum {
	None,
	Rotate_Left,
	Rotate_Right,
	Join_Group,
	Split_Group,
	Select_Group,
	Toggle_Sync,
	Capture,
	Captures,
	Console_View,
	Open_Report,
	Assets,
	Classes,
	Import_Model,
	Face_Editor,
	Animation_Editor,
	Fold,
	New_Project,
	Routes,
	Attributes,
	Game_Folder,
	Launch,
	Play,
	Play_Mod,
	Snap_Size,
	Sculpt,
	Visual_Script,
	Chapter_Mission,
	Chapter_Intro,
	Chapter_Win,
	Chapter_Loss,
	Environment_View,
	Weather_Apply,
	Weather_Adjust,
	Time_Preset,
	Live_Preview,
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
	Copy_Entity,
	Paste_Entity,
	Duplicate,
	Coordinate,
	Theme,
	Preferences_View,
	Layout_Load,
	Layout_Save,
	Layout_Reset,
	Layouts,
	Bindings,
	Key_Edit,
	Key_Reset,
	Key_Scroll,
	Key_Search,
	Choose_Option,
	Settings_Tab,
	Mod_List,
	Option,
	Reset_Options,
	Scale_Up,
	Scale_Down,
	Scale_Reset,
	New_Mission,
	Props,
	Choose_Prop,
	Remove_Prop,
	Recover_Local,
	Review_Disk,
	Review_Page,
	Review_Local,
	Review_External,
	Review_Save,
	Underwater,
	Grass,
	Submerged,
	Heatmap,
	Detach_Entities,
	Detach_Inspector,
	Swap_Panels,
	Dock_All,
	Drag_Entities,
	Drag_Inspector,
}
Button :: struct {
	box: Region,
	cmd: Command,
	arg: int,
}
Desk :: struct {
	docks:                                                         Dock_Layout,
	heat:                                                          Heat_Options,
	before_preview:                                                Command,
	previewing:                                                    bool,
	settings:                                                      bool,
	prefs:                                                         Preferences,
	placing:                                                       int,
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
	left, right := dock_widths(&desk)
	if desk.docks.swapped {left, right = right, left}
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


title_bar :: proc(r: ^sdl.Renderer, v: ^Preview) {
	w := desk.w

	dialog_rect(r, 0, 0, w, 36, Edge)
	brand(r, 13, 8)
	ui_text(r, 43, 9, "Workbench", Ink, true)
	for title, i in sections[1:] {
		b := Region{menu_left(i), 3, menu_left(i + 1) - menu_left(i) - 1, 30}
		if register(b, .Menu, i + 1) ||
		   desk.menu == i + 1 {dialog_rect(r, b.x, b.y, b.w, b.h, Raised)}
		ui_text(r, b.x + 10, 9, title, Ink)
	}
	if w > 880 {
		name := os.base(os.dir(v.path))
		if v.path == "" {name = "Mission editor"}
		name, _ = strings.replace_all(name, "%20", " ", context.temp_allocator)
		if v.scene.chapter !=
		   0 {name = fmt.tprintf("%s    %s", chapter_title(v.scene.chapter), name)}
		mid := min(w - 772, ui_width(name))
		ui_text(r, max(528, (w - mid) / 2), 9, name, Soft, false, mid)
	}
	if w > 754 {
		b := Region{w - 219, 5, 207, 26}
		dialog_rect(r, b.x, b.y, b.w, b.h, Border if register(b, .Palette) else Raised)
		icon(r, b.x + 8, 10, .Search, Soft)
		keys := shortcut(.Palette)
		ui_text(r, b.x + 33, 9, "Find command", Soft, false, max(20, b.w - 65 - ui_width(keys)))
		keycap(r, w - 18, 7, keys)
	}
}

toolbar :: proc(r: ^sdl.Renderer, v: ^Preview) {
	title_bar(r, v)
	w := desk.w
	m := &v.scene
	dialog_rect(r, 0, 36, w, 39, Pane)
	dialog_rect(r, 0, 75, w, 1, Edge)
	button(r, {7, 40, 32, 31}, .Folder, "", .Open)
	button(r, {41, 40, 106, 31}, .Save, "Save copy", .Save, false, map_dirty(m^))
	button(r, {157, 40, 32, 31}, .Undo, "", .Undo, false, m.history.cursor > 0)
	button(
		r,
		{190, 40, 32, 31},
		.Redo,
		"",
		.Redo,
		false,
		m.history.cursor < len(m.history.changes),
	)
	button(r, {235, 40, 83, 31}, .Pointer, "Select", .Select, !desk.move && desk.placing == 0)
	button(r, {319, 40, 78, 31}, .Move, "Move", .Move, desk.move && desk.placing == 0)
	if w >= 640 {
		button(r, {412, 40, 82, 31}, .Magnet, snap_labels[snap_index], .Snap, desk.snap)
		if w >= 705 {button(r, {494, 40, 32, 31}, .Grid, "", .Grid, desk.grid)}
	}
	right := w - 47
	button(r, {right, 40, 34, 31}, .Settings, "", .Preferences_View, desk.settings)
	if w >= 970 {
		right -= 82
		l, rhs := Command.Left, Command.Right
		if desk.docks.swapped {l, rhs = rhs, l}
		frame := layout()
		button(r, {right, 40, 34, 31}, .PanelLeft, "", l, frame.x > 0)
		button(r, {right + 38, 40, 34, 31}, .PanelRight, "", rhs, frame.x + frame.w < desk.w)
	}
	if w >= 890 {
		right -= 89
		button(r, {right, 40, 80, 31}, .Camera, "Eden", .Launch, false, len(m.data) > 0)
	}
	if w >=
	   1230 {right -= 82; button(r, {right, 40, 78, 31}, .Flag, "Play", .Play, false, len(m.data) > 0)}
	left := 543
	if has_elevation(v) && right - left >= 200 {
		view_switch(r, left, 42)
		left += 208
	}
	if right - left >= 96 {
		button(r, {left, 40, 84, 31}, .Plus, "Place", .Props, desk.placing > 0, len(m.data) > 0)
		left += 88
	}
	tools := [7]Command {
		.Routes,
		.Environment_View,
		.Live_Preview,
		.Visual_Script,
		.Sculpt,
		.Fit,
		.Satellite,
	}
	icons := [7]Icon{.Pin, .Sun, .Eye, .Command, .Layers, .Maximize, .Globe}
	for cmd, i in tools {
		if left + 36 > right {break}
		button(
			r,
			{left, 40, 34, 31},
			icons[i],
			"",
			cmd,
			cmd == .Satellite && desk.satellite && island_map(v).atlas != nil,
		)
		left += 36
	}
	for x in ([]int{150, 227, 404}) {dialog_rect(r, x, 45, 1, 21, Border)}
}

bottom_bar :: proc(r: ^sdl.Renderer, v: ^Preview, a: Region) {
	y := desk.h - 28
	dialog_rect(r, 0, y, desk.w, 28, Edge)
	msg := v.status
	if desk.placing > 0 &&
	   msg ==
		   "" {msg = fmt.tprintf("Place %s    Click to place    Esc to cancel", prop_at(desk.placing - 1).name)}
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
	right := draw_metrics(r, y)
	m := &v.scene
	dirty := map_dirty(m^)
	state := "Modified" if dirty else "Saved" if v.exported != "" else "Ready"
	right -= ui_width(state, true)
	ui_text(r, right, y + 5, state, Gold if dirty else Accent, true)
	if inside(a) && desk.mode != .Relief {
		pos := point_on_map(m, a)
		label := fmt.tprintf("E  %.1f     N  %.1f", pos.x, pos.z)
		width := ui_width(label)
		if right - width >= 340 {
			right -= width + 22
			ui_text(r, right, y + 5, label, Soft)
		}
	}
	ui_text(r, 12, y + 5, msg, Soft, false, max(0, right - 34))
}

view_switch :: proc(r: ^sdl.Renderer, x, y: int) {
	dialog_rect(r, x, y, 194, 27, Edge)
	for cmd, i in ([3]Command{.Map_View, .Relief, .Split}) {
		labels := [3]string{"2D", "3D", "Split"}
		icons := [3]Icon{.Map, .Box, .Layout}
		b := Region{x + 2 + i * 61, y + 2, 60 if i < 2 else 68, 23}
		active := desk.mode == cmd || (i == 0 && desk.mode == .None)
		hover := register(b, cmd)
		if active || hover {dialog_rect(r, b.x, b.y, b.w, b.h, Chosen if active else Raised)}
		color := Accent if active else Soft
		icon(r, b.x + 7, b.y + 3, icons[i], color)
		ui_text(r, b.x + 29, b.y + 2, labels[i], color, active)
	}
}
