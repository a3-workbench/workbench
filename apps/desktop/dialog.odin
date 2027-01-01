// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/dialog"
import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

Dialog_Editor :: struct {
	field:                                        Dialog_Field,
	draft:                                        [48]u8,
	length, aspect:                               int,
	replace:                                      bool,
	doc, saved, before:                           dialog.Layout,
	history:                                      dialog.History,
	window:                                       ^sdl.Window,
	path, hpp:                                    string,
	index:                                        int,
	mouse_x, mouse_y, scroll:                     int,
	drag_x, drag_y:                               int,
	exists, dragging, resizing, editing, closing: bool,
	status:                                       string,
}

run_dialog :: proc(
	window: ^sdl.Window,
	renderer: ^sdl.Renderer,
	layout_path: string,
	smoke: bool,
) -> bool {
	if !strings.has_suffix(layout_path, ".a3dialog") {
		fmt.eprintln("Expected a .a3dialog layout path.")
		return false
	}
	path := fmt.aprintf("%s.hpp", layout_path[:len(layout_path) - len(".a3dialog")])
	defer delete(path)
	e := Dialog_Editor {
		window = window,
		path   = layout_path,
		hpp    = path,
		index  = -1,
	}
	defer dialog.destroy(&e.history)
	if os.exists(layout_path) {
		ok: bool
		e.doc, ok = dialog.load(layout_path)
		if !ok ||
		   smoke {fmt.eprintln("Cannot open layout or smoke path already exists."); return false}
		e.saved = e.doc
		e.exists = true
	}
	sdl.SetWindowTitle(window, "A3 Workbench   Dialog editor")
	sdl.SetWindowSize(window, 1080, 612)
	if !sdl.SetRenderLogicalPresentation(renderer, 1080, 612, .LETTERBOX) {return false}
	defer end_typing(window)
	if smoke {return dialog_smoke(&e, renderer)}
	for {
		if !dialog_draw(&e, renderer) {return false}
		free_all(context.temp_allocator)
		event: sdl.Event
		if !sdl.WaitEvent(&event) {return false}
		fallback_text(&event)
		sdl.ConvertEventToRenderCoordinates(renderer, &event)
		if dialog_event(&e, &event) {return true}
	}
}

dialog_save :: proc(e: ^Dialog_Editor) -> bool {
	if !dialog.save(e.path, &e.doc, &e.saved if e.exists else nil) {
		e.status = "Save failed. Check the file for external changes."
		return false
	}
	e.saved = e.doc
	e.exists = true
	e.status = "Saved layout."
	return true
}

dialog_export :: proc(e: ^Dialog_Editor) -> bool {
	if msg := dialog.export_checked(e.hpp, &e.doc); msg != "" {e.status = msg; return false}
	e.status = "Exported HPP alongside layout."
	return true
}

dialog_smoke :: proc(e: ^Dialog_Editor, r: ^sdl.Renderer) -> bool {
	dialog_pointer_down(e, 142, 52)
	dialog_pointer_down(e, 85, 125)
	dialog_drag(e, 145, 175)
	dialog_commit(e)
	dialog_pointer_down(e, 319, 195)
	dialog_drag(e, 349, 215)
	dialog_commit(e)
	w := e.doc.items[0]
	if w.x != 10 || w.y != 8 || w.w != 23 || w.h != 6 {return false}
	for field in ([]Dialog_Field{.Class, .IDD, .IDC}) {
		b := dialog_field_box(field)
		dialog_pointer_down(e, b.x + 4, b.y + 4)
		if e.field != field {return false}
		if fallback_window != nil && field == .Class {
			key: sdl.Event
			key.type = .KEY_DOWN
			key.key.scancode = .A
			fallback_text(&key)
			if key.type != .TEXT_INPUT || string(key.text.text) != "a" {return false}
			dialog_event(e, &key)
			if e.length != 1 || e.draft[0] != 97 {return false}
			e.replace = true
		}
		value := "WorkbenchPanel" if field == .Class else "8021"
		dialog_property_input(e, value)
		if !dialog_accept_field(e) || dialog_value(e, field) != value {return false}
	}
	for _ in 0 ..< 3 {dialog_action(e, 3)}
	if e.doc.items[0] != w ||
	   dialog.display_id(&e.doc) != dialog.Default_IDD ||
	   dialog.display_name(&e.doc) != dialog.Default_Name {return false}
	if !dialog_save(e) || !dialog_export(e) {return false}
	restored, ok := dialog.load(e.path)
	return ok && restored == e.doc && dialog_draw(e, r)
}

dialog_event :: proc(e: ^Dialog_Editor, ev: ^sdl.Event) -> bool {
	#partial switch ev.type {
	case .QUIT, .WINDOW_CLOSE_REQUESTED:
		if !dialog_accept_field(e) {return false}
		dialog_commit(e)
		if e.saved == e.doc || e.closing {return true}
		e.closing = true
		e.status = "Unsaved changes. Save or close again to discard."
	case .MOUSE_BUTTON_DOWN:
		if ev.button.button == sdl.BUTTON_LEFT {
			if !dialog_accept_field(e) {return false}
			dialog_commit(e)
			e.closing = false
			dialog_pointer_down(e, int(ev.button.x), int(ev.button.y))
		}
	case .MOUSE_MOTION:
		e.mouse_x, e.mouse_y = int(ev.motion.x), int(ev.motion.y)
		if e.dragging {dialog_drag(e, int(ev.motion.x), int(ev.motion.y))}
	case .MOUSE_WHEEL:
		if e.mouse_x >= 839 && e.mouse_y >= 344 && e.mouse_y < 576 {
			delta := ev.wheel.y
			if ev.wheel.direction == .FLIPPED {delta = -delta}
			if delta != 0 {
				step := 1 if delta < 0 else -1
				e.scroll = clamp(e.scroll + step, 0, max(0, e.doc.count - 8))
			}
		}
	case .MOUSE_BUTTON_UP:
		if e.dragging && ev.button.button == sdl.BUTTON_LEFT {dialog_commit(e)}
	case .WINDOW_FOCUS_LOST:
		dialog_commit(e)
	case .KEY_DOWN:
		if !ev.key.repeat {
			e.closing = false
			dialog_key(e, ev.key)
		}
	case .TEXT_INPUT:
		if e.field != .None {dialog_property_input(e, string(ev.text.text)); return false}
		if e.editing {
			w := &e.doc.items[e.index]
			if !dialog.set_label(w, fmt.tprintf("%s%s", dialog.label(w), string(ev.text.text))) {
				e.status = "Use up to 48 printable ASCII characters without quotes or backslashes."
			}
		}
	}
	return false
}
