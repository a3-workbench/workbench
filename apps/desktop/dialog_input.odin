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

dialog_pointer_down :: proc(e: ^Dialog_Editor, x, y: int) {
	if x >= 24 && x < 824 && y >= 14 && y < 46 {
		dialog_action(e, (x - 24) / 100)
		return
	}
	if x >= 856 && x < 1060 && y >= 262 && y < 294 {
		dialog_action(e, 8)
		return
	}
	if x < 24 || x >= 824 || y < 80 || y >= 530 {return}
	e.index = -1
	e.status = ""
	for i := e.doc.count - 1; i >= 0; i -= 1 {
		w := &e.doc.items[i]
		dx, dy := x - 24 - 10 * w.x, y - 80 - 10 * w.y
		if dx < 0 || dx >= 10 * w.w || dy < 0 || dy >= 10 * w.h {continue}
		e.index = i
		e.before = e.doc
		e.dragging = true
		e.drag_x = x
		e.drag_y = y
		e.resizing = dx >= 10 * w.w - 12 && dy >= 10 * w.h - 12
		return
	}
}

dialog_drag :: proc(e: ^Dialog_Editor, x, y: int) {
	if !e.dragging {return}
	old := e.before.items[e.index]
	dx, dy := (x - e.drag_x) / 10, (y - e.drag_y) / 10
	w := &e.doc.items[e.index]
	if e.resizing {dialog.resize(w, old.w + dx, old.h + dy)} else {dialog.move(w, old.x + dx, old.y + dy)}
}
