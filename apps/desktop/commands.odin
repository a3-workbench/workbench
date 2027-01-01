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
	{1, .New_Mission, "New mission", "Ctrl N"},
	{1, .Open, "Open file", "Ctrl O"},
	{1, .Save, "Save mission copy", "Ctrl S"},
	{1, .Preferences_View, "Preferences", "Ctrl ,"},
	{2, .Undo, "Undo", "Ctrl Z"},
	{2, .Redo, "Redo", "Ctrl Y"},
	{2, .Props, "Place object", "P"},
	{2, .Remove_Prop, "Remove new object", "Delete"},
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
	desk.settings = cmd == .Preferences_View || cmd == .Option || cmd == .Reset_Options
	stop_input()
	desk.welcome = false
	if cmd == .Select ||
	   cmd == .Move ||
	   cmd == .Open ||
	   cmd == .Row ||
	   cmd == .New_Mission ||
	   cmd == .Close {desk.placing = 0}
	#partial switch cmd {
	case .Preferences_View:
		return
	case .Option:
		cycle_option(arg)
	case .Reset_Options:
		desk.prefs = {}; desk.scale = 0; desk.left = 246; desk.right = 276
	case .New_Mission, .Props, .Remove_Prop, .Choose_Prop:
		prop_command(v, cmd, arg)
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
			refresh_bounds(m)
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
		cycle_theme()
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
		m.zoom = min(m.zoom * 1.5, 4096)
	case .Zoom_Out:
		m.zoom = max(m.zoom / 1.5, 0.001)
	case .Overview:
		jump_overview(v)
	}
}

hotkeys := [3]string{"Ctrl K", "Q / W", "Home"}

overlays :: proc(r: ^sdl.Renderer, v: ^Preview) {
	if desk.settings {preferences_panel(r); return}
	if desk.typing == .Props {prop_menu(r); return}
	if desk.menu != 0 || desk.typing == .Palette {desk.count = 0; command_list(r); return}
	if !desk.welcome {return}
	desk.count = 0
	x, y := (desk.w - 416) / 2, (desk.h - 268) / 2
	dialog_rect(r, x + 5, y + 6, 416, 268, Edge)
	dialog_rect(r, x, y, 416, 268, Pane)
	dialog_rect(r, x, y, 416, 268, Border, true)
	brand(r, x + 20, y + 19)
	ui_text(r, x + 54, y + 19, "Workbench", Ink, true)
	button(r, {x + 372, y + 13, 32, 30}, .Cross, "", .Close)
	dialog_rect(r, x, y + 55, 416, 1, Border)
	ui_text(r, x + 20, y + 72, "Drop a mission folder, SQM, OBJ, PAA or PNG here.", Ink)
	for row, i in ([]string{"Find commands", "Select or move entities", "Fit the map to all entities"}) {
		ui_text(r, x + 20, y + 107 + i * 26, row, Soft)
		ui_text(r, x + 320, y + 107 + i * 26, hotkeys[i], Ink)
	}
	button(r, {x + 18, y + 210, 120, 36}, .Folder, "Open file", .Open, true)
	button(r, {x + 148, y + 210, 144, 36}, .Plus, "New mission", .New_Mission)
	button(r, {x + 294, y + 210, 108, 36}, .Map, "View map", .Close)
}
