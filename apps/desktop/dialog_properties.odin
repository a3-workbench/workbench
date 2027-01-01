// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/dialog"
import "core:fmt"
import sdl "vendor:sdl3"

Dialog_Field :: enum {
	None,
	Class,
	IDD,
	IDC,
}
Dialog_Aspect := [?]string{"16:9", "16:10", "4:3", "21:9"}

dialog_bounds :: proc(e: ^Dialog_Editor) -> Region {
	switch e.aspect {
	case 1:
		return {64, 80, 720, 450}
	case 2:
		return {124, 80, 600, 450}
	case 3:
		return {24, 134, 800, 343}
	}
	return {24, 80, 800, 450}
}

dialog_widget_bounds :: proc(e: ^Dialog_Editor, w: ^dialog.Widget) -> Region {
	b := dialog_bounds(e)
	x, y := w.x * b.w / dialog.Width, w.y * b.h / dialog.Height
	return {
		b.x + x,
		b.y + y,
		(w.x + w.w) * b.w / dialog.Width - x,
		(w.y + w.h) * b.h / dialog.Height - y,
	}
}

dialog_field_box :: proc(field: Dialog_Field) -> Region {
	switch field {
	case .Class:
		return {76, 541, 214, 32}
	case .IDD:
		return {337, 541, 106, 32}
	case .IDC:
		return {487, 541, 71, 32}
	case .None:
		return {}
	}
	return {}
}

dialog_value :: proc(e: ^Dialog_Editor, field: Dialog_Field) -> string {
	switch field {
	case .Class:
		return dialog.display_name(&e.doc)
	case .IDD:
		return fmt.tprintf("%d", dialog.display_id(&e.doc))
	case .IDC:
		if e.index >= 0 {return fmt.tprintf("%d", e.doc.items[e.index].id)}
	case .None:
	}
	return ""
}

dialog_fields :: proc(e: ^Dialog_Editor, r: ^sdl.Renderer) {
	for field in ([]Dialog_Field{.Class, .IDD, .IDC}) {
		b := dialog_field_box(field)
		ui_text(r, b.x - (52 if field == .Class else 34), b.y + 7, fmt.tprintf("%v", field), Soft)
		active := e.field == field
		dialog_rect(r, b.x, b.y, b.w, b.h, Chosen if active && e.replace else Pane)
		dialog_rect(r, b.x, b.y, b.w, b.h, Accent if active else Border, true)
		text := dialog_value(e, field)
		if active {
			text = string(e.draft[:e.length])
			for ui_width(text) > b.w - 16 {text = text[1:]}
			if !e.replace {dialog_rect(r, b.x + 8 + ui_width(text), b.y + 8, 1, 16, Accent)}
		}
		ui_text(r, b.x + 8, b.y + 7, text, Ink, false, b.w - 16)
	}
	for label, i in Dialog_Aspect {
		x := 576 + 62 * i
		if i == e.aspect {dialog_rect(r, x, 541, 60, 32, Chosen)}
		ui_text(r, x + (60 - ui_width(label)) / 2, 548, label, Accent if i == e.aspect else Soft)
	}
}

dialog_property_hit :: proc(e: ^Dialog_Editor, x, y: int) -> bool {
	if y < 541 || y >= 573 {return false}
	if x >= 576 && x < 824 {e.aspect = (x - 576) / 62; return true}
	for field in ([]Dialog_Field{.Class, .IDD, .IDC}) {
		b := dialog_field_box(field)
		if x < b.x || x >= b.x + b.w || field == .IDC && e.index < 0 {continue}
		if !sdl.StartTextInput(e.window) {return false}
		e.field = field
		e.length = copy(e.draft[:], dialog_value(e, field))
		e.replace = true
		e.status = "Type to replace. Enter applies, Escape cancels."
		return true
	}
	return false
}

dialog_accept_field :: proc(e: ^Dialog_Editor, cancel := false) -> bool {
	if e.field == .None {return true}
	if !cancel {
		before := e.doc
		text := string(e.draft[:e.length])
		switch e.field {
		case .Class:
			if !dialog.set_display_name(
				&e.doc,
				text,
			) {e.status = "Use a class identifier starting with a letter or underscore."; return false}
		case .IDD:
			if !dialog.set_display_id(
				&e.doc,
				text,
			) {e.status = "Enter a positive display ID up to nine digits."; return false}
		case .IDC:
			if !dialog.set_control_id(
				&e.doc,
				e.index,
				text,
			) {e.status = "Use a unique control ID between 1000 and 99999."; return false}
		case .None:
		}
		dialog.remember(&e.history, &before, &e.doc)
	}
	_ = sdl.StopTextInput(e.window)
	e.field = .None
	e.status = ""
	return true
}

dialog_property_input :: proc(e: ^Dialog_Editor, text: string) {
	n := 0 if e.replace else e.length
	if n + len(text) > len(e.draft) {e.status = "Maximum length is 48 characters."; return}
	for c in text {
		if c >= '0' && c <= '9' {continue}
		if e.field == .Class &&
		   (c == '_' || c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z') {continue}
		e.status = "Use letters, digits and underscores for class names, digits only for IDs."
		return
	}
	e.length = n + copy(e.draft[n:], text)
	e.replace = false
}

dialog_property_key :: proc(e: ^Dialog_Editor, key: sdl.KeyboardEvent) {
	#partial switch key.scancode {
	case .RETURN, .KP_ENTER:
		dialog_accept_field(e)
	case .ESCAPE:
		dialog_accept_field(e, true)
	case .A:
		if key.mod & sdl.KMOD_CTRL != {} {e.replace = true}
	case .BACKSPACE, .DELETE:
		e.length = 0 if e.replace else max(0, e.length - 1)
		e.replace = false
	}
}
