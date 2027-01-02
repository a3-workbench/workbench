// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Level :: enum {
	Info,
	Warning,
	Error,
}
Log_Line :: struct {
	level:   Level,
	message: string,
	stamp:   u64,
	report:  bool,
}
Console :: struct {
	lines:                        [512]Log_Line,
	total, scroll, filter, focus: int,
	visible:                      bool,
	last:                         string,
}
console: Console
levels := [Level]string {
	.Info    = "Info",
	.Warning = "Warning",
	.Error   = "Error",
}
level_color :: proc(level: Level) -> int {
	if level == .Warning {return Gold}
	if level == .Error {return 0xF58B7E}
	return Accent
}

clear_messages :: proc() {
	for line in console.lines {delete(line.message)}
	delete(console.last)
	console = {}
}

notify :: proc(level: Level, message: string) {
	add_message(level, message, false)
}

add_message :: proc(level: Level, message: string, report: bool) {
	if message == "" {return}
	line := &console.lines[console.total % len(console.lines)]
	delete(line.message)
	line^ = {level, strings.clone(message[:min(2048, len(message))]), sdl.GetTicks(), report}
	console.total += 1
	record_log(line^)
	if console.focus <= console.total - len(console.lines) {console.focus = 0}
	if !report {console.scroll = 0} else if console.scroll > 0 && (console.filter == 0 || console.filter == int(level) + 1) {
		console.scroll = min(len(console.lines) - 1, console.scroll + 1)
	}
}

observe_status :: proc(v: ^Preview) {
	poll_rpt()
	if console.last == v.status {return}
	delete(console.last)
	console.last = strings.clone(v.status)
	if v.status == "" {return}
	lower := strings.to_lower(v.status, context.temp_allocator)
	level := Level.Info
	for tag in ([]string{"cannot", "could not", "invalid", "failed", "error", "unavailable"}) {
		if strings.contains(lower, tag) {level = .Error; break}
	}
	if level == .Info {
		for tag in ([]string{"before", "requires", "unsaved", "warning", "unsupported"}) {
			if strings.contains(lower, tag) {level = .Warning; break}
		}
	}
	notify(level, v.status)
}

present_editor :: proc(r: ^sdl.Renderer) -> bool {
	draw_browser(r)
	if face_editor.active {draw_face(r)}
	if anim_editor.active {draw_anim(r)}
	if importer.active {draw_import(r)}
	if console.visible {draw_console(r)}
	if capture_pending {
		capture_pending = false
		path := capture_frame(r, capture_folder())
		if path == "" {notify(.Error, "Screenshot failed. Check folder permissions.")} else {
			notify(.Info, fmt.tprintf("Saved %s    Shift F12 opens folder", os.base(path)))
		}
	}
	if !console.visible && console.total > 0 {
		line := console.lines[(console.total - 1) % len(console.lines)]
		if !line.report && sdl.GetTicks() - line.stamp < 3600 {
			w := min(desk.w - 36, 490, ui_width(line.message) + 44)
			x, y := desk.w - w - 18, desk.h - 88
			dialog_rect(r, x, y, w, 42, Pane)
			dialog_rect(r, x, y, w, 42, Border, true)
			dialog_rect(r, x, y, 3, 42, level_color(line.level))
			ui_text(r, x + 16, y + 12, line.message, Ink, false, w - 27)
		}
	}
	return present_frame(r)
}

draw_console :: proc(r: ^sdl.Renderer) {
	top := desk.h / 2
	dialog_rect(r, 0, top, desk.w, desk.h - top, Edge)
	dialog_rect(r, 0, top, desk.w, 41, Pane)
	ui_text(r, 16, top + 12, "Console", Ink, true)
	for label, i in ([4]string{"All", "Info", "Warning", "Error"}) {
		x := 106 + 77 * i
		if i == console.filter {dialog_rect(r, x, top + 5, 74, 30, Chosen)}
		ui_text(r, x + 10, top + 11, label, Ink)
	}
	if desk.w >=
	   732 {ui_text(r, desk.w - 302, top + 12, "Stop log" if session_log.file != nil else "Log to file", Accent)}
	ui_text(r, desk.w - 183, top + 12, "Copy", Accent)
	ui_text(r, desk.w - 111, top + 12, "Clear", Soft)
	icon(r, desk.w - 34, top + 12, .Cross, Soft)
	rpt_bar(r, top + 41)
	if console.focus > 0 {draw_console_context(r, top + 75); return}
	n := 0
	for i in 0 ..< min(console.total, len(console.lines)) {
		line := console.lines[(console.total - i - 1) % len(console.lines)]
		if console.filter > 0 && console.filter != int(line.level) + 1 {continue}
		n += 1
		if n <= console.scroll {continue}
		y := top + 83 + (n - console.scroll - 1) * 24
		if y > desk.h - 25 {break}
		ui_text(r, 16, y, "RPT" if line.report else fmt.tprintf("%ds", line.stamp / 1000), Dim)
		ui_text(r, 90, y, levels[line.level], level_color(line.level))
		ui_text(r, 180, y, line.message, Ink, false, desk.w - 199)
	}
	if n == 0 {ui_text(r, 16, top + 83, "No messages", Soft)}
	console.scroll = min(console.scroll, max(0, n - 1))
}

console_event :: proc(r: ^sdl.Renderer, e: ^sdl.Event) -> bool {
	if !console.visible {return false}
	#partial switch e.type {
	case .KEY_DOWN:
		if e.key.scancode ==
		   .ESCAPE {if console.focus > 0 {console.focus = 0} else {console.visible = false}}
	case .MOUSE_WHEEL:
		console.scroll = max(0, console.scroll - int(e.wheel.y))
	case .MOUSE_BUTTON_DOWN:
		if !sdl.ConvertEventToRenderCoordinates(r, e) {return true}
		x, y := int(e.button.x), int(e.button.y) - desk.h / 2
		if y < 0 {console.visible = false; return true}
		if y >= 75 {
			if console.focus == 0 {select_console_line((y - 79) / 24)}
			return true
		}
		if y >= 41 {rpt_click(x); return true}
		switch {
		case x >= desk.w - 50:
			console.visible = false
		case x >= desk.w - 120:
			clear_messages(); console.visible = true
		case x >= desk.w - 192:
			copy_console(console.focus > 0)
		case desk.w >= 732 && x >= desk.w - 313:
			toggle_log()
		case x >= 106 && x < 414:
			console.filter = (x - 106) / 77; console.scroll = 0; console.focus = 0
		}
	case .TEXT_INPUT, .MOUSE_BUTTON_UP, .MOUSE_MOTION:
	case:
		return false
	}
	return true
}

select_console_line :: proc(row: int) {
	skip := row + console.scroll
	for i in 0 ..< min(console.total, len(console.lines)) {
		index := console.total - i
		line := console.lines[(index - 1) % len(console.lines)]
		if console.filter > 0 && console.filter != int(line.level) + 1 {continue}
		if skip == 0 {console.focus = index; return}
		skip -= 1
	}
}

shell_event :: proc(v: ^Preview, r: ^sdl.Renderer, e: ^sdl.Event) -> bool {
	if e.type == .KEY_DOWN && !e.key.repeat {
		ctrl := e.key.mod & sdl.KMOD_CTRL != {} && e.key.mod & (sdl.KMOD_ALT | sdl.KMOD_GUI) == {}
		if e.key.scancode == .F12 {
			if e.key.mod & sdl.KMOD_SHIFT != {} {show_captures()} else {capture_pending = true}
			return true
		}
		if ctrl && e.key.scancode == .J {console.visible = !console.visible; return true}
	}
	if e.type == .DROP_FILE && e.drop.data != nil && rpt_path(string(e.drop.data)) {
		open_rpt(string(e.drop.data))
		return true
	}
	if console_event(r, e) {return true}
	if e.type == .QUIT || e.type == .WINDOW_CLOSE_REQUESTED {return false}
	if e.type == .DROP_FILE &&
	   (browser.active ||
			   importer.active ||
			   anim_editor.active ||
			   script_open() ||
			   attributes_open() ||
			   project_form.active ||
			   console.visible) {notify(.Warning, "Close the active panel before importing."); return true}
	if face_editor.active {return face_event(v, r, e)}
	if anim_editor.active {return anim_event(v, r, e)}
	if importer.active {return import_event(v, r, e)}
	if browser_event(v, r, e) {return true}
	if e.type == .KEY_DOWN &&
	   !e.key.repeat &&
	   e.key.mod & sdl.KMOD_CTRL != {} &&
	   e.key.mod & (sdl.KMOD_ALT | sdl.KMOD_GUI) == {} &&
	   !attributes_open() &&
	   !script_open() &&
	   !project_form.active &&
	   !desk.settings &&
	   !v.scene.dragging {
		if e.key.scancode == .B ||
		   e.key.scancode == .L {open_browser(v, e.key.scancode == .L); return true}
	}
	return false
}
