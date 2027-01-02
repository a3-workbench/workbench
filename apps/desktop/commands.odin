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
	{1, .Help, "Game folder and setup", "F1"},
	{4, .Launch, "Open in Eden", ""},
	{4, .Play, "Play installed scenario", ""},
	{4, .Play_Mod, "Quick play with mod...", ""},
	{2, .Snap_Size, "Cycle snap spacing", "Shift G"},
	{2, .Sculpt, "Sculpt terrain", ""},
	{2, .Visual_Script, "Visual SQF editor", ""},
	{1, .New_Project, "New project", "Ctrl Shift N"},
	{1, .New_Mission, "New mission", "Ctrl N"},
	{1, .Open, "Open file", "Ctrl O"},
	{1, .Save, "Save mission copy", "Ctrl S"},
	{1, .Review_Disk, "Review external edits", ""},
	{1, .Recover_Local, "Save local snapshot", ""},
	{1, .Preferences_View, "Preferences", "Ctrl ,"},
	{2, .Undo, "Undo", "Ctrl Z"},
	{2, .Redo, "Redo", "Ctrl Y"},
	{2, .Attributes, "Entity attributes", "Enter"},
	{4, .Chapter_Mission, "Mission", ""},
	{4, .Chapter_Intro, "Intro", ""},
	{4, .Chapter_Win, "Outro (win)", ""},
	{4, .Chapter_Loss, "Outro (loss)", ""},
	{2, .Routes, "Waypoint tool", "Shift P"},
	{4, .Environment_View, "Mission environment", "Ctrl E"},
	{2, .Props, "Place object", "P"},
	{2, .Remove_Prop, "Remove new object", "Delete"},
	{2, .Search, "Find entity", "Ctrl F"},
	{2, .Select, "Select", "Q"},
	{2, .Move, "Move", "W"},
	{2, .Copy_Entity, "Copy entity", "Ctrl C"},
	{2, .Paste_Entity, "Paste entity", "Ctrl V"},
	{2, .Duplicate, "Duplicate selection", "Ctrl D"},
	{2, .Copy_Position, "Copy position", "Ctrl Shift C"},
	{2, .Snap, "Toggle snapping", "G"},
	{4, .Live_Preview, "Mission preview", "F5"},
	{3, .Fit, "Fit all", "Home"},
	{3, .Focus, "Focus selection", "F"},
	{3, .Grid, "Toggle grid", ""},
	{5, .Heatmap, "Entity density heatmap", ""},
	{3, .Satellite, "Satellite imagery", ""},
	{3, .Left, "Entity list", ""},
	{3, .Right, "Inspector", ""},
	{3, .Map_View, "Map view", "1"},
	{3, .Relief, "Terrain view", "2"},
	{3, .Underwater, "Underwater view", ""},
	{3, .Submerged, "Next submerged structure", ""},
	{3, .Grass, "Toggle nearby grass", ""},
	{3, .Split, "Split views", "3"},
	{3, .Full, "Maximize viewport", "Space"},
	{5, .Detach_Entities, "Pop out or dock Entities", ""},
	{5, .Detach_Inspector, "Pop out or dock Inspector", ""},
	{5, .Swap_Panels, "Swap panel sides", ""},
	{5, .Dock_All, "Dock all panels", ""},
	{3, .Layouts, "Saved layouts", ""},
	{3, .Bindings, "Keyboard shortcuts", ""},
	{3, .Theme, "Switch color theme", "Ctrl T"},
	{3, .Scale_Up, "Larger interface", "Ctrl +"},
	{3, .Scale_Down, "Smaller interface", "Ctrl -"},
	{3, .Scale_Reset, "Reset interface scale", "Ctrl 0"},
	{5, .Assets, "Project files", "Ctrl B"},
	{5, .Classes, "Class names", "Ctrl L"},
	{5, .Capture, "Screenshot", "F12"},
	{5, .Face_Editor, "Face painter", ""},
	{5, .Animation_Editor, "Animation sequencer", ""},
	{5, .Import_Model, "Import model", ""},
	{5, .Captures, "Open screenshots", "Shift F12"},
	{5, .Open_Report, "Follow game report", ""},
	{5, .Console_View, "Console", "Ctrl J"},
	{4, .Join_Group, "Group with active unit", "Ctrl G"},
	{4, .Split_Group, "Ungroup units", "Ctrl Shift G"},
	{4, .Select_Group, "Select group", "Shift A"},
	{4, .Toggle_Sync, "Toggle synchronization", "Ctrl I"},
	{4, .Rotate_Left, "Rotate left 15°", "Shift R"},
	{4, .Rotate_Right, "Rotate right 15°", "R"},
	{6, .Palette, "Commands", "Ctrl K"},
}

stop_input :: proc() {
	if desk.typing != .None {end_typing(input_window())}
	desk.typing = .None; desk.query = ""; desk.menu = 0
}

start_input :: proc(cmd: Command) {
	stop_input()
	desk.typing = cmd
	desk.choice = 0
	if cmd == .Search {desk.scroll = 0; desk.search = ""}
	begin_typing(input_window())
}

execute :: proc(v: ^Preview, cmd: Command, arg := 0) {
	m := &v.scene
	if m.dragging {return}
	v.status = ""
	old := desk.menu
	prepare_command(cmd)
	if desk.settings {preference_action(v, cmd, arg); return}
	#partial switch cmd {
	case .Face_Editor,
	     .Animation_Editor,
	     .Import_Model,
	     .Assets,
	     .Classes,
	     .Capture,
	     .Captures,
	     .Open_Report,
	     .Console_View:
		tool_command(v, cmd)
	case .Game_Folder, .Launch, .Play, .Play_Mod, .Visual_Script, .Sculpt, .Snap_Size:
		tool_command(v, cmd)
	case .Attributes:
		open_attributes(v)
	case .Chapter_Mission, .Chapter_Intro, .Chapter_Win, .Chapter_Loss:
		switch_chapter(v, int(cmd) - int(Command.Chapter_Mission))
	case .Environment_View, .Weather_Apply, .Weather_Adjust, .Time_Preset:
		environment_command(v, cmd, arg)
	case .Live_Preview:
		begin_preview(v)
	case .Routes:
		waypoint_toggle(v)
	case .Fold:
		folded[arg] = !folded[arg]
	case .New_Project:
		begin_project(v)
	case .New_Mission, .Props, .Remove_Prop, .Choose_Prop:
		prop_command(v, cmd, arg)
	case .Open:
		choose_file(desk.window)
	case .Recover_Local:
		recover_local(v)
	case .Review_Disk:
		begin_review(v)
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
		environment_open = false
		desk.search = ""; desk.scroll = 0
	case .Menu:
		if old != arg {desk.menu = arg}
	case .Rotate_Left, .Rotate_Right, .Join_Group, .Split_Group, .Select_Group, .Toggle_Sync:
		formation_command(v, cmd)
	case .Row:
		select_point(m, arg, sdl.GetModState(), false)
	case .Help:
		desk.welcome = true
	case .Copy_Entity, .Paste_Entity, .Duplicate, .Copy_Position, .Coordinate, .Adjust:
		entity_command(v, cmd, arg)
	case .Detach_Entities, .Detach_Inspector, .Swap_Panels, .Dock_All:
		dock_command(cmd)
	case .Resize_Left, .Resize_Right, .Drag_Entities, .Drag_Inspector:
		desk.action = cmd
	case:
		view_command(v, cmd, arg)
	}
}

view_command :: proc(v: ^Preview, cmd: Command, slot := 0) {
	m := &v.scene
	#partial switch cmd {
	case .Layouts:
		preference_page = 3
	case .Layout_Save, .Layout_Reset, .Layout_Load:
		profile_action(v, cmd, slot)
	case .Fit:
		map_action(v, 2); desk.camera = {}; center_camera(m, true)
	case .Focus:
		focus_point(m); center_camera(m)
	case .Map_View:
		leave_underwater()
		desk.mode = .Map_View
	case .Submerged:
		next_submerged(v)
	case .Underwater, .Grass:
		viewport_option(v, cmd)
	case .Relief, .Split:
		if !has_elevation(v) {
			v.status = "Drop the world PBO, WRP or mod folder to load terrain."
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
	case .Heatmap:
		heat_command(m, slot)
	case .Grid:
		desk.grid = !desk.grid
	case .Satellite:
		if island_map(v).atlas == nil {
			v.status = "No satellite imagery loaded for this world."
		} else {desk.satellite = !desk.satellite}
	case .Snap:
		desk.snap = !desk.snap
	case .Full:
		desk.full = !desk.full
	case .Left:
		desk.no_left = !desk.no_left && !desk.docks.detached[.Entities] && !desk.full
		desk.docks.detached[.Entities] = false; desk.full = false
	case .Right:
		desk.no_right = !desk.no_right && !desk.docks.detached[.Inspector] && !desk.full
		desk.docks.detached[.Inspector] = false; desk.full = false
	case .Zoom_In:
		a := map_area(layout()); zoom_map(m, a.w, a.h, 1.5)
	case .Zoom_Out:
		m.zoom = max(m.zoom / 1.5, 0.001)
	case .Overview:
		jump_overview(v)
	}
}


overlays :: proc(r: ^sdl.Renderer, v: ^Preview) {
	if environment_open {environment_panel(r); return}
	if desk.settings {preferences_panel(r); return}
	if desk.typing == .Props {prop_menu(r); return}
	if desk.menu != 0 || desk.typing == .Palette {desk.count = 0; command_list(r); return}
	if desk.welcome {setup_panel(r)}

}


entity_command :: proc(v: ^Preview, cmd: Command, arg: int) {
	m := &v.scene
	#partial switch cmd {
	case .Copy_Entity:
		copy_entity(v)
	case .Paste_Entity:
		paste_entity(v, false)
	case .Duplicate:
		if copy_entity(v) {paste_entity(v, true)}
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
	}
}

begin_preview :: proc(v: ^Preview) {
	if !has_elevation(v) {
		v.status = "Load terrain for this mission before previewing."
		return
	}
	desk.before_preview = desk.mode
	view_command(v, .Relief)
	desk.placing = 0
	desk.previewing = true
}

tool_command :: proc(v: ^Preview, cmd: Command) {
	#partial switch cmd {
	case .Face_Editor:
		open_face(v)
	case .Animation_Editor:
		open_anim(v)
	case .Import_Model:
		choose_file(desk.window)
	case .Assets, .Classes:
		open_browser(v, cmd == .Classes)
	case .Capture:
		capture_pending = true
	case .Captures:
		show_captures()
	case .Open_Report:
		choose_rpt()
	case .Console_View:
		console.visible = true
	case .Game_Folder:
		desk.welcome = true
		choose_file(desk.window, false, true)
	case .Launch:
		launch_mission(v)
	case .Play_Mod:
		if scenario_name(v) != "" {choose_file(desk.window, folder = true, play_mod = true)}
	case .Play:
		launch_scenario(v)
	case .Visual_Script:
		open_script(v)
	case .Sculpt:
		begin_sculpt(v)
	case .Snap_Size:
		cycle_snap()
	}
}

prepare_command :: proc(cmd: Command) {
	profile_stop()
	mod_search_end()
	if key_panel.searching && cmd != .Key_Scroll {binding_end_search()}
	if cmd != .Key_Edit &&
	   cmd != .Key_Reset &&
	   cmd != .Key_Scroll &&
	   cmd != .Key_Search &&
	   cmd != .Reset_Options {key_panel = {}}
	if cmd != .Reset_Options {binding_action(.None, 0)}
	desk.settings =
		cmd == .Bindings ||
		cmd == .Key_Edit ||
		cmd == .Key_Reset ||
		cmd == .Key_Scroll ||
		cmd == .Key_Search ||
		cmd == .Choose_Option ||
		cmd == .Layouts ||
		cmd == .Layout_Save ||
		cmd == .Layout_Reset ||
		cmd == .Mod_List ||
		cmd == .Settings_Tab ||
		cmd == .Preferences_View ||
		cmd == .Option ||
		cmd == .Reset_Options
	stop_input()
	if desk.welcome && cmd != .Game_Folder {save_setup()}
	desk.welcome = false
	if cmd == .Select ||
	   cmd == .Move ||
	   cmd == .Open ||
	   cmd == .Row ||
	   cmd == .New_Mission ||
	   cmd == .Close {desk.placing = 0}
}
