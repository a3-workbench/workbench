// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "core:strings"
import sdl "vendor:sdl3"

Attribute_Input :: struct {
	data:        [dynamic]u8,
	caret, mark: int,
}

attribute_step :: proc(b: ^Attribute_Input, at, direction: int) -> int {
	i := clamp(at + direction, 0, len(b.data))
	for i > 0 && i < len(b.data) && b.data[i] & 0xc0 == 0x80 {i += direction}
	return i
}

attribute_replace :: proc(b: ^Attribute_Input, value: string, limit: int) -> bool {
	lo, hi := min(b.mark, b.caret), max(b.mark, b.caret)
	n := len(b.data) + len(value) - (hi - lo)
	if n > limit || !mission.attribute_value(value) {return false}
	suffix := len(b.data) - hi
	if n > len(b.data) {resize(&b.data, n)}
	copy(b.data[lo + len(value):lo + len(value) + suffix], b.data[hi:hi + suffix])
	copy(b.data[lo:lo + len(value)], value)
	resize(&b.data, n)
	b.mark = lo + len(value)
	b.caret = b.mark
	return true
}

attribute_edit :: proc(a: ^Attribute_Panel, text: string) {
	if stance_active(a) {return}
	b := &a.search if a.searching else &a.editor
	if a.searching && strings.contains_any(text, "\r\n") {return}
	if !attribute_replace(b, text, 128 if a.searching else 65536) {
		a.message = "Input exceeds the field limit."
		return
	}
	a.message = ""
	if a.searching {filter_attributes(a)}
}

attribute_shortcut :: proc(a: ^Attribute_Panel, k: sdl.KeyboardEvent, b: ^Attribute_Input) {
	#partial switch k.scancode {
	case .F:
		if attribute_modified(a) {a.message = "Apply or discard this edit first."; return}
		a.searching = true
		a.search.mark = 0
		a.search.caret = len(a.search.data)
	case .A:
		b.mark = 0
		b.caret = len(b.data)
	case .X, .C:
		lo, hi := min(b.mark, b.caret), max(b.mark, b.caret)
		if lo == hi {lo, hi = 0, len(b.data)}
		text := strings.clone_to_cstring(string(b.data[lo:hi]))
		defer delete(text)
		if sdl.SetClipboardText(text) && k.scancode == .X {
			b.mark, b.caret = lo, hi
			attribute_edit(a, "")
		}
	case .V:
		text := sdl.GetClipboardText()
		if text == nil {return}
		defer sdl.free(text)
		value := string(cstring(text))
		if len(value) > 0 {attribute_edit(a, value)}
	}
}

attribute_key :: proc(v: ^Preview, a: ^Attribute_Panel, k: sdl.KeyboardEvent, rows: int) {
	b := &a.search if a.searching else &a.editor
	shift := k.mod & sdl.KMOD_SHIFT != {}
	if stance_active(a) && stance_key(a, k) {return}
	if k.mod & sdl.KMOD_CTRL != {} {attribute_shortcut(a, k, b); return}
	#partial switch k.scancode {
	case .ESCAPE:
		if attribute_modified(
			a,
		) {attribute_select(a, a.row); a.searching = true} else {close_attributes()}
	case .RETURN, .KP_ENTER:
		if a.searching {a.searching = len(a.results) == 0; return}
		if shift {attribute_edit(a, "\n"); return}
		if apply_attribute(v, a) {a.searching = true}
	case .TAB:
		if attribute_modified(a) {a.message = "Apply or discard this edit first."; return}
		if len(a.results) > 0 {a.searching = !a.searching}
	case .UP, .DOWN, .PAGEUP, .PAGEDOWN:
		if !a.searching && (k.scancode == .UP || k.scancode == .DOWN) {
			attribute_vertical(a, k.scancode == .DOWN, shift)
			return
		}
		step := rows if k.scancode == .PAGEUP || k.scancode == .PAGEDOWN else 1
		if k.scancode == .UP || k.scancode == .PAGEUP {step = -step}
		attribute_browse(a, a.row + step, rows)
	case .LEFT, .RIGHT, .HOME, .END:
		switch {
		case k.scancode == .HOME:
			b.caret = 0
		case k.scancode == .END:
			b.caret = len(b.data)
		case !shift && b.mark != b.caret:
			b.caret = min(b.mark, b.caret) if k.scancode == .LEFT else max(b.mark, b.caret)
		case:
			b.caret = attribute_step(b, b.caret, -1 if k.scancode == .LEFT else 1)
		}
		if !shift {b.mark = b.caret}
	case .BACKSPACE, .DELETE:
		if b.mark ==
		   b.caret {b.mark = attribute_step(b, b.caret, -1 if k.scancode == .BACKSPACE else 1)}
		attribute_edit(a, "")
	}
}

attributes_event :: proc(v: ^Preview, e: ^sdl.Event, x, y: int) -> bool {
	if !attributes_open() {return false}
	a := &attribute_panel
	g := attributes_layout(desk.w, desk.h)
	#partial switch e.type {
	case .TEXT_INPUT:
		attribute_edit(a, string(e.text.text))
	case .KEY_DOWN:
		attribute_key(v, a, e.key, g.rows)
	case .MOUSE_MOTION:
		desk.x, desk.y = int(e.motion.x), int(e.motion.y)
		if a.dragging {attribute_pointer(a, g, true)}
	case .MOUSE_BUTTON_UP, .WINDOW_FOCUS_LOST:
		a.dragging = false
	case .MOUSE_BUTTON_DOWN:
		desk.x, desk.y = int(e.button.x), int(e.button.y)
		if e.button.button != sdl.BUTTON_LEFT {return true}
		switch {
		case inside(g.close):
			close_attributes()
		case inside(g.apply):
			if apply_attribute(v, a) {a.searching = true}
		case inside(g.search):
			if attribute_modified(a) {a.message = "Apply or discard this edit first."; return true}
			a.searching = true
			attribute_pointer(a, g, false)
		case inside(g.editor) && len(a.results) > 0:
			a.searching = false
			if stance_active(a) {stance_click(a, g.editor)} else {attribute_pointer(a, g, false)}
		case inside(g.list):
			row := a.scroll + (desk.y - g.list.y) / 30
			if row < len(a.results) {attribute_browse(a, row, g.rows); a.searching = false}
		}
	case .MOUSE_WHEEL:
		desk.x, desk.y = x, y
		a.scroll = clamp(a.scroll - int(e.wheel.y * 3), 0, max(0, len(a.results) - g.rows))
	}
	return true
}
