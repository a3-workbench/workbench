// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/dialog"
import sdl "vendor:sdl3"

dialog_commit :: proc(e: ^Dialog_Editor) {
	if !e.dragging && !e.editing {return}
	if e.editing {
		_ = sdl.StopTextInput(e.window)
		e.status = ""
	}
	e.editing = false
	e.dragging = false
	dialog.remember(&e.history, &e.before, &e.doc)
}

dialog_key :: proc(e: ^Dialog_Editor, key: sdl.KeyboardEvent) {
	if e.dragging {return}
	if e.field != .None {dialog_property_key(e, key); return}
	if e.editing {
		#partial switch key.scancode {
		case .ESCAPE:
			e.doc = e.before; dialog_commit(e)
		case .RETURN:
			dialog_commit(e)
		case .BACKSPACE:
			w := &e.doc.items[e.index]
			if w.length > 0 {w.length -= 1; w.caption[w.length] = 0}
		}
		return
	}
	if key.mod & sdl.KMOD_CTRL != {} {
		#partial switch key.scancode {
		case .S:
			dialog_save(e)
		case .E:
			dialog_export(e)
		case .Z:
			dialog_action(e, 3)
		case .Y:
			dialog_action(e, 4)
		}
		return
	}
	if key.scancode == .TAB && e.doc.count > 0 {
		e.index = (e.index + 1) % e.doc.count
		dialog_reveal(e)
		return
	}
	if e.index < 0 {return}
	w := &e.doc.items[e.index]
	before := e.doc
	#partial switch key.scancode {
	case .F2:
		dialog_action(e, 8)
	case .DELETE:
		dialog_action(e, 5); return
	case .UP:
		dialog.move(w, w.x, w.y - 1)
	case .DOWN:
		dialog.move(w, w.x, w.y + 1)
	case .LEFT:
		dialog.move(w, w.x - 1, w.y)
	case .RIGHT:
		dialog.move(w, w.x + 1, w.y)
	}
	dialog.remember(&e.history, &before, &e.doc)
}

dialog_action :: proc(e: ^Dialog_Editor, button: int) {
	if !dialog_enabled(e, button) {return}
	defer dialog_reveal(e)
	e.status = ""
	before := e.doc
	switch button {
	case 0, 1, 2:
		e.index = dialog.add(&e.doc, dialog.Kind(button))
		if e.index < 0 {e.status = "No free controls."}
	case 3, 4:
		if dialog.restore(&e.history, &e.doc, button == 4) {e.index = -1}
		return
	case 5:
		dialog.remove(&e.doc, e.index)
		e.index = -1
	case 6:
		dialog_save(e)
	case 7:
		dialog_export(e)
	case 8:
		if e.index >= 0 && sdl.StartTextInput(e.window) {
			e.editing = true
			e.before = e.doc
			e.status = "Enter to apply. Escape to cancel."
		}
	}
	dialog.remember(&e.history, &before, &e.doc)
}

dialog_reveal :: proc(e: ^Dialog_Editor) {
	if e.index >= 0 {e.scroll = clamp(e.scroll, max(0, e.index - 7), e.index)}
	e.scroll = min(e.scroll, max(0, e.doc.count - 8))
}

dialog_button :: proc(i: int) -> (int, int) {
	left := [8]int{14, 106, 203, 319, 404, 491, 606, 699}
	width := [8]int{90, 95, 102, 83, 85, 96, 89, 125}
	return left[i], width[i]
}

dialog_enabled :: proc(e: ^Dialog_Editor, i: int) -> bool {
	switch i {
	case 0, 1, 2:
		return e.doc.count < len(e.doc.items)
	case 3:
		return len(e.history.past) > 0
	case 4:
		return len(e.history.future) > 0
	case 5, 8:
		return e.index >= 0
	case 7:
		return e.doc.count > 0
	}
	return true
}

dialog_toolbar_hit :: proc(x, y: int) -> int {
	if y < 40 || y >= 71 {return -1}
	for i in 0 ..< 8 {
		left, width := dialog_button(i)
		if x >= left && x < left + width {return i}
	}
	return -1
}

dialog_caption_hit :: proc(x, y: int) -> bool {
	return x >= 856 && x < 1062 && y >= 252 && y < 284
}

dialog_row :: proc(e: ^Dialog_Editor, x, y: int) -> int {
	if x < 839 || x >= 1074 || y < 344 || y >= 576 {return -1}
	row := e.scroll + (y - 344) / 29
	return row if row < e.doc.count else -1
}

dialog_pointer_down :: proc(e: ^Dialog_Editor, x, y: int) {
	if dialog_property_hit(e, x, y) {return}
	if action := dialog_toolbar_hit(x, y); action >= 0 {
		dialog_action(e, action)
		return
	}
	if dialog_caption_hit(x, y) {
		dialog_action(e, 8)
		return
	}
	if row := dialog_row(e, x, y); row >= 0 {
		e.index = row
		e.status = ""
		return
	}
	canvas := dialog_bounds(e)
	if x < canvas.x ||
	   x >= canvas.x + canvas.w ||
	   y < canvas.y ||
	   y >= canvas.y + canvas.h {return}
	e.index = -1
	e.status = ""
	for i := e.doc.count - 1; i >= 0; i -= 1 {
		w := &e.doc.items[i]
		b := dialog_widget_bounds(e, w)
		dx, dy := x - b.x, y - b.y
		if dx < 0 || dx >= b.w || dy < 0 || dy >= b.h {continue}
		e.index = i
		dialog_reveal(e)
		e.before = e.doc
		e.dragging = true
		e.drag_x = x
		e.drag_y = y
		e.resizing = dx >= b.w - 12 && dy >= b.h - 12
		return
	}
}

dialog_drag :: proc(e: ^Dialog_Editor, x, y: int) {
	if !e.dragging {return}
	old := e.before.items[e.index]
	canvas := dialog_bounds(e)
	dx, dy := (x - e.drag_x) * dialog.Width / canvas.w, (y - e.drag_y) * dialog.Height / canvas.h
	w := &e.doc.items[e.index]
	if e.resizing {dialog.resize(w, old.w + dx, old.h + dy)} else {dialog.move(w, old.x + dx, old.y + dy)}
}
