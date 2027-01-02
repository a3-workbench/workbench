// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:strings"
import sdl "vendor:sdl3"

KEY_ROWS :: 7
key_panel: struct {
	first, capture, conflict: int,
	error:                    string,
	confirm, searching:       bool,
	filter:                   [32]u8,
	n:                        int,
}

binding_action :: proc(cmd: Command, i: int) {
	confirm := key_panel.confirm
	key_panel.capture = 0
	key_panel.error = ""; key_panel.conflict = 0
	key_panel.confirm = false
	#partial switch cmd {
	case .Key_Search:
		key_panel.searching = true
		begin_typing(desk.window)
	case .Bindings:
		preference_page = 4
		key_panel.first = 0
	case .Key_Scroll:
		key_panel.first = clamp(key_panel.first + i, 0, max(0, binding_results().count - KEY_ROWS))
	case .Key_Edit:
		key_panel.capture = i + 1
	case .Key_Reset:
		bind_key(i, factory_keys[i])
	case .Reset_Options:
		if !confirm {key_panel.confirm = true; return}
		if !store_bindings(factory_keys) {key_panel.error = "Could not save shortcuts."}
	}
}

bind_key :: proc(i: int, c: Chord) {
	if i < 0 || i >= len(commands) || fixed_key(commands[i].cmd) {return}
	if bindings[i] != c {
		if other := binding_owner(bindings, c); other >= 0 {
			key_panel.error = "Already assigned"; key_panel.conflict = other + 1
			return
		}
		next := bindings
		next[i] = c
		if !store_bindings(next) {key_panel.error = "Could not save shortcuts."; return}
	}
	key_panel.capture = 0
	key_panel.error = ""; key_panel.conflict = 0
}

binding_event :: proc(e: ^sdl.Event) -> bool {
	if !desk.settings || preference_page != 4 {return false}
	if e.type == .WINDOW_FOCUS_LOST {binding_end_search(); binding_action(.None, 0); return false}
	if key_panel.searching && filter_event(e) {return true}
	if e.type == .MOUSE_WHEEL {
		if key_panel.capture == 0 {
			move := int(e.wheel.y)
			if e.wheel.direction == .FLIPPED {move = -move}
			binding_action(.Key_Scroll, -move)
		}
		return true
	}
	if e.type != .KEY_DOWN {return false}
	if e.key.repeat {return true}
	k := e.key
	if key_panel.capture == 0 {
		#partial switch k.scancode {
		case .F:
			if k.mod & sdl.KMOD_CTRL != {} {binding_action(.Key_Search, 0)}
		case .PAGEUP:
			binding_action(.Key_Scroll, -KEY_ROWS)
		case .PAGEDOWN:
			binding_action(.Key_Scroll, KEY_ROWS)
		case .UP:
			binding_action(.Key_Scroll, -1)
		case .DOWN:
			binding_action(.Key_Scroll, 1)
		case .ESCAPE:
			if !key_panel.confirm {desk.settings = false}
			binding_action(.None, 0)
		}
		return true
	}
	i := key_panel.capture - 1
	#partial switch k.scancode {
	case .ESCAPE:
		binding_action(.None, 0)
	case .BACKSPACE:
		bind_key(i, {})
	case .LCTRL, .RCTRL, .LSHIFT, .RSHIFT, .LALT, .RALT, .LGUI, .RGUI:
		return true
	case:
		c := event_chord(k)
		if c ==
		   {} {key_panel.conflict = 0; key_panel.error = "Unsupported shortcut."} else {bind_key(i, c)}
	}
	return true
}

bindings_panel :: proc(r: ^sdl.Renderer, x, y, w: int) {
	list := binding_results()
	first := min(key_panel.first, max(0, list.count - KEY_ROWS))
	count := min(KEY_ROWS, list.count - first)
	binding_header(r, x, y, w, first, count, list.count)
	if count == 0 {ui_text(r, x + 8, y + 52, "No matching commands", Soft)}
	for i, row in list.items[first:first + count] {
		item := commands[i]
		top := y + 32 + row * 36
		b := Region{x, top, w - 42, 34}
		fixed := fixed_key(item.cmd)
		active := key_panel.capture == i + 1
		hover := !fixed && register(b, .Key_Edit, i)
		if active || hover {dialog_rect(r, x, top, b.w, 34, Chosen if active else Raised)}
		icon(r, x + 7, top + 9, command_icon(item.cmd), Soft)
		ui_text(r, x + 35, top + 8, item.title, Ink, false, w - 259)
		if active {
			ui_text(r, x + w - 170, top + 8, "Press keys...", Accent)
		} else if item.shortcut == "" {
			ui_text(r, x + w - 135, top + 8, "Unassigned", Dim)
		} else {
			keycap(r, x + w - 55, top + 6, item.shortcut)
		}
		if fixed {ui_text(r, x + w - 266, top + 8, "Global", Soft)} else if bindings[i] != factory_keys[i] {
			button(r, {x + w - 34, top + 2, 32, 30}, .Rotate, "", .Key_Reset, false, true, i)
		}
	}
	tip := "Click a command to edit. Global shortcuts are fixed."
	if key_panel.capture != 0 {tip = "Press a shortcut. Backspace clears it. Esc cancels."}
	if key_panel.confirm {tip = "Click Restore defaults again to reset all mission shortcuts."}
	if key_panel.error != "" {tip = key_panel.error}
	if key_panel.conflict != 0 {
		other := commands[key_panel.conflict - 1]
		if fixed_key(other.cmd) {
			tip = fmt.tprintf("Reserved for %s. Choose a different shortcut.", other.title)
		} else {
			tip = fmt.tprintf("Already assigned to %s. Clear that binding first.", other.title)
		}
	}
	ui_text(r, x, y + 292, tip, Gold if key_panel.error != "" else Soft, false, w)
}

Binding_List :: struct {
	items: [len(commands)]int,
	count: int,
}

binding_results :: proc() -> Binding_List {
	result: Binding_List
	words := strings.fields(string(key_panel.filter[:key_panel.n]), context.temp_allocator)
	for item, i in commands {
		ok := true
		for word in words {
			if !matches(item.title, word) &&
			   !matches(item.shortcut, word) &&
			   !matches(sections[item.section], word) {ok = false; break}
		}
		if ok {result.items[result.count] = i; result.count += 1}
	}
	return result
}

binding_end_search :: proc() {
	if key_panel.searching {end_typing(desk.window); key_panel.searching = false}
}

filter_event :: proc(e: ^sdl.Event) -> bool {
	d := &key_panel
	if e.type == .KEY_DOWN {fallback_text(e)}
	if e.type == .TEXT_INPUT {
		for ch in string(e.text.text) {
			if ch >= 32 && ch < 127 && d.n < len(d.filter) {d.filter[d.n] = u8(ch); d.n += 1}
		}
		d.first = 0
		return true
	}
	if e.type != .KEY_DOWN {return false}
	#partial switch e.key.scancode {
	case .ESCAPE:
		d.n = 0; d.first = 0; binding_end_search()
	case .BACKSPACE:
		d.n = max(0, d.n - 1); d.first = 0
	case .RETURN:
		binding_end_search()
		list := binding_results()
		if list.count > 0 {
			i := list.items[min(list.count - 1, d.first)]
			if !fixed_key(commands[i].cmd) {binding_action(.Key_Edit, i)}
		}
	case .UP, .DOWN, .PAGEUP, .PAGEDOWN:
		return false
	}
	return true
}

binding_header :: proc(r: ^sdl.Renderer, x, y, w, first, count, total: int) {
	d := &key_panel
	b := Region{x, y, w - 272, 29}
	dialog_rect(r, b.x, b.y, b.w, b.h, Edge)
	hover := register(b, .Key_Search)
	if d.searching ||
	   hover {dialog_rect(r, b.x, b.y, b.w, b.h, Accent if d.searching else Border, true)}
	icon(r, x + 7, y + 7, .Search, Soft)
	text := string(d.filter[:d.n])
	if d.n == 0 &&
	   !d.searching {ui_text(r, x + 32, y + 5, "Find command or shortcut", Soft)} else {ui_text(r, x + 32, y + 5, text, Ink, false, b.w - 44)}
	if d.searching {dialog_rect(r, x + 33 + min(b.w - 42, ui_width(text)), y + 6, 1, 17, Accent)}
	label :=
		fmt.tprintf("%d - %d of %d", first + 1, first + count, total) if total > 0 else "0 results"
	ui_text(r, x + w - 249, y + 5, label, Soft)
	for title, i in ([2]string{"Previous", "Next"}) {
		box := Region{x + w - 138 + i * 79, y, 76 if i == 0 else 59, 29}
		ok := first > 0 if i == 0 else first + count < total
		if ok && register(box, .Key_Scroll, -KEY_ROWS if i == 0 else KEY_ROWS) {
			dialog_rect(r, box.x, box.y, box.w, box.h, Raised)
		}
		ui_text(r, box.x + (box.w - ui_width(title)) / 2, y + 5, title, Accent if ok else Dim)
	}
}
