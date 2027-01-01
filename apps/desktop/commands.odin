// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "core:fmt"
import sdl "vendor:sdl3"

Entry :: struct {
	section:         int,
	cmd:             Command,
	title, shortcut: string,
}
commands := [?]Entry {
	{1, .Open, "Open file", "Ctrl O"},
	{1, .Save, "Save mission copy", "Ctrl S"},
	{2, .Undo, "Undo", "Ctrl Z"},
	{2, .Redo, "Redo", "Ctrl Y"},
	{2, .Search, "Find entity", "Ctrl F"},
	{2, .Select, "Select", "Q"},
	{2, .Move, "Move", "W"},
	{2, .Copy_Position, "Copy position", "Ctrl C"},
	{2, .Snap, "Snap to metre", "G"},
	{3, .Fit, "Fit all", "Home"},
	{3, .Focus, "Focus selection", "F"},
	{3, .Grid, "Toggle grid", ""},
	{3, .Satellite, "Satellite imagery", ""},
	{3, .Left, "Entity list", ""},
	{3, .Right, "Inspector", ""},
	{3, .Map_View, "Map view", "1"},
	{3, .Relief, "Terrain view", "2"},
	{3, .Split, "Split views", "3"},
	{3, .Full, "Maximize viewport", "Space"},
	{3, .Theme, "Switch color theme", "Ctrl T"},
	{3, .Scale_Up, "Larger interface", "Ctrl +"},
	{3, .Scale_Down, "Smaller interface", "Ctrl -"},
	{3, .Scale_Reset, "Reset interface scale", "Ctrl 0"},
	{4, .Help, "Quick start", "F1"},
	{4, .Palette, "Commands", "Ctrl K"},
}

stop_input :: proc() {
	if desk.typing != .None {_ = sdl.StopTextInput(desk.window)}
	desk.typing = .None; desk.query = ""; desk.menu = 0
}

start_input :: proc(cmd: Command) {
	stop_input()
	desk.typing = cmd
	desk.choice = 0
	if cmd == .Search {desk.scroll = 0; desk.search = ""}
	_ = sdl.StartTextInput(desk.window)
}

execute :: proc(v: ^Preview, cmd: Command, arg := 0) {
	m := &v.scene
	if m.dragging {return}
	v.status = ""
	old := desk.menu
	stop_input()
	desk.welcome = false
	#partial switch cmd {
	case .Open:
		choose_file(desk.window)
	case .Save:
		map_save(v)
	case .Undo:
		map_action(v, 0)
	case .Redo:
		map_action(v, 1)
	case .Select:
		desk.move = false
	case .Move:
		desk.move = true
	case .Search:
		desk.no_left = false; desk.full = false; start_input(.Search)
	case .Palette:
		start_input(.Palette)
	case .Close:
		desk.search = ""; desk.scroll = 0
	case .Menu:
		if old != arg {desk.menu = arg}
	case .Row:
		m.selected = arg
	case .Help:
		desk.welcome = true
	case .Copy_Position:
		if m.selected >= 0 {
			p := m.points[m.selected].position
			if sdl.SetClipboardText(fmt.ctprintf("[%.3f, %.3f, %.3f]", p.x, p.z, p.y)) {
				v.status = "Copied east, north and elevation."
			}
		}
	case .Coordinate:
		if m.selected >= 0 {
			desk.axis = arg
			start_input(.Coordinate)
			v.status = "Type a coordinate and press Enter. Esc cancels."
		}
	case .Adjust:
		if m.selected >= 0 {
			p := &m.points[m.selected]
			before := p.position
			axis := abs(arg) - 1
			p.position[axis] += 1 if arg > 0 else -1
			if abs(p.position[axis]) > 1e8 {p.position = before; return}
			history.remember(&m.history, {m.selected, before, p.position})
			map_bounds(m)
		}
	case .Resize_Left, .Resize_Right:
		desk.action = cmd
	case:
		view_command(v, cmd)
	}
}

view_command :: proc(v: ^Preview, cmd: Command) {
	m := &v.scene
	#partial switch cmd {
	case .Fit:
		map_action(v, 2); desk.camera = {}; center_camera(m, true)
	case .Focus:
		focus_point(m); center_camera(m)
	case .Map_View:
		desk.mode = .Map_View
	case .Relief, .Split:
		if len(desk.heights) == 0 || !altis(v) {
			v.status = "Drop your Arma 3 Addons directory to load Altis terrain."
			return
		}
		if desk.camera.distance == 0 {center_camera(m)}
		desk.mode = cmd
	case .Theme:
		desk.warm = !desk.warm
	case .Scale_Up:
		desk.scale = min(4, desk.scale + 1)
	case .Scale_Down:
		desk.scale = max(0, desk.scale - 1)
	case .Scale_Reset:
		desk.scale = 0
	case .Grid:
		desk.grid = !desk.grid
	case .Satellite:
		if desk.background == nil || !altis(v) {
			v.status = "Altis requires a local Arma 3 Addons folder."
		} else {desk.satellite = !desk.satellite}
	case .Snap:
		desk.snap = !desk.snap
	case .Full:
		desk.full = !desk.full
	case .Left:
		desk.no_left = !desk.no_left; desk.full = false
	case .Right:
		desk.no_right = !desk.no_right; desk.full = false
	case .Zoom_In:
		m.zoom = min(m.zoom * 1.5, 1024)
	case .Zoom_Out:
		m.zoom = max(m.zoom / 1.5, 0.25)
	case .Overview:
		a := layout()
		small := min(f64(desk.w - a.x - a.w - 46) / max(50, m.span.x), 160 / max(50, m.span.y))
		m.center =
			m.origin +
			[2]f64{f64(desk.x - (desk.w + a.x + a.w) / 2), f64(desk.h - 132 - desk.y)} / small
		if desk.mode != .Map_View {desk.camera.center = m.center}
	}
}

hotkeys := [3]string{"Ctrl K", "Q / W", "Home"}
command_list :: proc(r: ^sdl.Renderer) {
	palette := desk.typing == .Palette
	x, y, w := 162 + (desk.menu - 1) * 53, 34, 252
	if palette {x = (desk.w - 460) / 2; y = 86; w = 460}
	entries: [len(commands)]Entry
	count := 0
	for c in commands {
		if palette && c.cmd != .Palette && matches(c.title, desk.query) ||
		   !palette && c.section == desk.menu {
			entries[count] = c
			count += 1
		}
	}
	desk.choice = clamp(desk.choice, 0, max(0, count - 1))
	first := 0
	if palette {
		rows := max(1, (desk.h - 150) / 31)
		first = max(0, desk.choice - rows + 1)
		count = min(count, first + rows)
	}
	h := max(1, count - first) * 31 + 10
	if palette {h += 44}
	dialog_rect(r, x + 4, y + 5, w, h, Edge)
	dialog_rect(r, x, y, w, h, Raised)
	dialog_rect(r, x, y, w, h, Border, true)
	if palette {
		dialog_rect(r, x + 8, y + 7, w - 16, 32, Edge)
		icon(r, x + 18, y + 15, .Search, Soft)
		ui_text(r, x + 46, y + 14, fmt.tprintf("%s|", desk.query), Ink, false, w - 70)
		y += 44
	}
	if count == 0 {ui_text(r, x + 16, y + 12, "No matching commands", Soft)}
	for c, i in entries[first:count] {
		b := Region{x + 4, y + 5 + i * 31, w - 8, 31}
		if register(b, c.cmd) ||
		   palette && desk.choice == i + first {dialog_rect(r, b.x, b.y, b.w, b.h, Chosen)}
		ui_text(r, x + 16, b.y + 6, c.title, Ink)
		ui_text(r, x + w - 16 - ui_width(c.shortcut), b.y + 6, c.shortcut, Soft)
	}
}

overlays :: proc(r: ^sdl.Renderer, v: ^Preview) {
	if desk.menu != 0 || desk.typing == .Palette {desk.count = 0; command_list(r); return}
	if !desk.welcome {return}
	desk.count = 0
	x, y := (desk.w - 416) / 2, (desk.h - 268) / 2
	dialog_rect(r, x + 5, y + 6, 416, 268, Edge)
	dialog_rect(r, x, y, 416, 268, Pane)
	dialog_rect(r, x, y, 416, 268, Border, true)
	brand(r, x + 20, y + 19)
	ui_text(r, x + 54, y + 19, "A3 Workbench", Ink, true)
	button(r, {x + 372, y + 13, 32, 30}, .Cross, "", .Close)
	dialog_rect(r, x, y + 55, 416, 1, Border)
	ui_text(r, x + 20, y + 72, "Drop a mission folder, SQM, PAA or PNG here.", Ink)
	for row, i in ([]string{"Find commands", "Select or move entities", "Fit the map to all entities"}) {
		ui_text(r, x + 20, y + 107 + i * 26, row, Soft)
		ui_text(r, x + 320, y + 107 + i * 26, hotkeys[i], Ink)
	}
	button(r, {x + 18, y + 210, 120, 36}, .Folder, "Open file", .Open, true)
	button(r, {x + 266, y + 210, 135, 36}, .Map, "View map", .Close)
}
