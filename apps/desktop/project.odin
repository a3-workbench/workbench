// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/project"
import "core:fmt"
import "core:strings"
import "core:sync"
import sdl "vendor:sdl3"

Project_Form :: struct {
	active: bool,
	kind:   project.Kind,
	name:   [32]u8,
	length: int,
	error:  string,
	folder: string,
}
project_form: Project_Form
// SDL invokes the picker on a foreign thread. The callback owns this buffer
// while busy. Transfer it to the UI thread only after the selection is final.
project_picker: struct {
	event: u32,
	busy:  bool,
	ready: bool,
	bytes: [128 * 1024]u8,
	n:     int,
}

begin_project :: proc(v: ^Preview) {
	if map_dirty(v.scene) || v.texture_dirty {
		v.status = "Save your changes before creating a project."
		return
	}
	stop_input()
	desk.welcome = false
	desk.placing = 0
	project_form = {
		active = true,
	}
	_ = sdl.StartTextInput(desk.window)
}

project_picked :: proc "c" (_: rawptr, files: [^]cstring, _: i32) {
	p := &project_picker
	p.n = 0
	if files == nil {p.n = -1}
	if files != nil && files[0] != nil {
		n := sdl.strnlen(files[0], len(p.bytes))
		if n >= len(p.bytes) {p.n = -1} else {
			sdl.memcpy(&p.bytes[0], rawptr(files[0]), n)
			p.n = int(n)
		}
	}
	e: sdl.Event
	e.type = sdl.EventType(p.event)
	sync.atomic_store(&p.ready, true)
	_ = sdl.PushEvent(&e)
}

project_browse :: proc() {
	p := &project_picker
	if p.event == 0 {p.event = sdl.RegisterEvents(1)}
	if p.event == 0 {project_form.error = "Cannot open the folder picker."; return}
	project_form.folder = ""
	p.busy = true
	sdl.ShowOpenFolderDialog(project_picked, nil, desk.window, nil, false)
}

project_submit :: proc(v: ^Preview, r: ^sdl.Renderer) {
	form := &project_form
	name := string(form.name[:form.length])
	if !project.valid_name(name) {
		form.error = "Use a valid name starting with a letter. Avoid reserved names."
		return
	}
	if form.folder == "" {project_browse(); return}
	path, reason := project.create(form.kind, name, form.folder)
	if reason != "" {form.error = reason; return}
	form.active = false
	if open_path(v, r, path) && form.kind != .Mission {
		if v.path == "" {v.path = strings.clone(path)}
		v.status =
			"Created terrain source and HEMTT addon." if form.kind == .Terrain else "Created HEMTT project."
	}
}

project_event :: proc(v: ^Preview, r: ^sdl.Renderer, e: ^sdl.Event) -> bool {
	form := &project_form
	if !form.active || e.type == .QUIT || e.type == .WINDOW_CLOSE_REQUESTED {return false}
	p := &project_picker
	if p.busy {
		if sync.atomic_load(&p.ready) {
			if p.n > 0 {form.folder = string(p.bytes[:p.n])}
			if p.n < 0 {form.error = "Cannot read the selected folder."}
			sync.atomic_store(&p.ready, false)
			p.busy = false
		}
		return true
	}
	#partial switch e.type {
	case .TEXT_INPUT:
		form.error = ""
		for c in string(e.text.text) {
			if c >= 32 && c < 127 && form.length < len(form.name) {
				form.name[form.length] = u8(c)
				form.length += 1
			}
		}
	case .KEY_DOWN:
		form.error = ""
		#partial switch e.key.scancode {
		case .ESCAPE:
			form.active = false
		case .RETURN:
			project_submit(v, r)
		case .BACKSPACE:
			form.length = max(0, form.length - 1)
		case .TAB, .RIGHT:
			form.kind = project.Kind((int(form.kind) + 1) % 3)
		case .LEFT:
			form.kind = project.Kind((int(form.kind) + 2) % 3)
		}
	case .MOUSE_MOTION, .MOUSE_BUTTON_DOWN:
		if !sdl.ConvertEventToRenderCoordinates(r, e) {return true}
		if e.type == .MOUSE_MOTION {
			desk.x, desk.y = int(e.motion.x), int(e.motion.y)
		} else if e.button.button == sdl.BUTTON_LEFT {
			desk.x, desk.y = int(e.button.x), int(e.button.y)
			form.error = ""
			for b, i in project_buttons() {
				if !inside(b) {continue}
				switch i {
				case 0, 1, 2:
					form.kind = project.Kind(i)
				case 3:
					project_browse()
				case 4:
					form.active = false
				case 5:
					project_submit(v, r)
				}
			}
		}
	}
	if !form.active {_ = sdl.StopTextInput(desk.window)}
	return true
}

project_buttons :: proc() -> [6]Region {
	x, y := (desk.w - 536) / 2, (desk.h - 366) / 2
	return {
		{x + 20, y + 53, 160, 34},
		{x + 188, y + 53, 160, 34},
		{x + 356, y + 53, 160, 34},
		{x + 20, y + 226, 496, 34},
		{x + 308, y + 312, 94, 34},
		{x + 410, y + 312, 106, 34},
	}
}

draw_project :: proc(r: ^sdl.Renderer) {
	f := &project_form
	if !f.active {return}
	x, y := (desk.w - 536) / 2, (desk.h - 366) / 2
	dialog_rect(r, x + 4, y + 5, 536, 366, Edge)
	dialog_rect(r, x, y, 536, 366, Pane)
	dialog_rect(r, x, y, 536, 366, Border, true)
	ui_text(r, x + 20, y + 16, "New project", Ink, true)
	titles := [6]string{"Mission", "Mod", "Terrain", "Choose parent folder", "Cancel", "Create"}
	summary := [3]string {
		"Altis mission with a playable NATO rifleman at the airfield.",
		"HEMTT project with a main addon and config.cpp.",
		"512 × 512 elevation grid and a HEMTT addon for Terrain Builder.",
	}
	if f.folder != "" {titles[3] = f.folder}
	if project_picker.busy {titles[3] = "Waiting for folder selection"}
	glyphs := [6]Icon{.Flag, .Box, .Globe, .Folder, .Cross, .Plus}
	for b, i in project_buttons() {
		active := i == int(f.kind) || i == 5
		bg := Chosen if active else Raised
		dialog_rect(r, b.x, b.y, b.w, b.h, Border if inside(b) else bg)
		color := Accent if active else Ink
		icon(r, b.x + 10, b.y + 9, glyphs[i], color)
		ui_text(r, b.x + 34, b.y + 8, titles[i], color, active, b.w - 42)
	}
	ui_text(r, x + 20, y + 96, summary[f.kind], Soft)
	ui_text(r, x + 20, y + 124, "Project name", Ink, true)
	dialog_rect(r, x + 20, y + 146, 496, 34, Edge)
	dialog_rect(r, x + 20, y + 146, 496, 34, Accent, true)
	name := string(f.name[:f.length])
	ui_text(r, x + 30, y + 154, fmt.tprintf("%s|", name), Ink, false, 474)
	ui_text(r, x + 20, y + 202, "Location", Ink, true)
	hint := "Use up to 32 letters, digits and underscores. Start with a letter."
	if name != "" {hint = fmt.tprintf("New folder    %s", project.folder(f.kind, name))}
	if f.folder == "" {titles[5] = "Browse"}
	if f.error != "" {hint = f.error}
	ui_text(r, x + 20, y + 272, hint, Gold if f.error != "" else Soft, false, 496)
}
