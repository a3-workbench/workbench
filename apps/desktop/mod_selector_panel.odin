// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

MOD_PAGE :: 5
MOD_SEARCH :: -1
MOD_ADD :: -2
MOD_PREV :: -3
MOD_NEXT :: -4
MOD_APPLY :: -5

mod_results :: proc() -> []int {
	m := &mod_selector
	query := string(m.filter[:m.n])
	indices := make([]int, len(m.folders), context.temp_allocator)
	n := 0
	for row, i in m.folders {
		if matches(row.title, query) || matches(row.path, query) {indices[n] = i; n += 1}
	}
	return indices[:n]
}

mod_scroll :: proc(delta: int) {
	m := &mod_selector
	m.first = clamp(m.first + delta, 0, max(0, len(mod_results()) - MOD_ROWS))
}

mod_search_end :: proc() {
	if mod_selector.searching {end_typing(desk.window); mod_selector.searching = false}
}

mod_action :: proc(v: ^Preview, arg: int) {
	m := &mod_selector
	m.notice = ""
	switch arg {
	case MOD_SEARCH:
		m.searching = true
		begin_typing(desk.window)
	case MOD_ADD:
		choose_file(desk.window, folder = true, mod_folder = true)
	case MOD_PREV:
		mod_scroll(-MOD_ROWS)
	case MOD_NEXT:
		mod_scroll(MOD_ROWS)
	case MOD_APPLY:
		apply_mods(v)
	case:
		if arg >= 0 && arg < len(m.folders) {m.folders[arg].enabled = !m.folders[arg].enabled}
	}
}

mod_selector_event :: proc(e: ^sdl.Event) -> bool {
	if !desk.settings || preference_page != MOD_PAGE {return false}
	m := &mod_selector
	if e.type == .WINDOW_FOCUS_LOST {mod_search_end(); return false}
	if e.type == .MOUSE_WHEEL {
		delta := int(e.wheel.y)
		mod_scroll(delta if e.wheel.direction == .FLIPPED else -delta)
		return true
	}
	if e.type == .TEXT_INPUT && m.searching {
		for ch in string(e.text.text) {
			if ch >= 32 && ch < 127 && m.n < len(m.filter) {m.filter[m.n] = u8(ch); m.n += 1}
		}
		m.first = 0
		return true
	}
	if e.type != .KEY_DOWN {return false}
	if m.searching {fallback_text(e)}
	#partial switch e.key.scancode {
	case .PAGEUP:
		mod_scroll(-MOD_ROWS)
	case .PAGEDOWN:
		mod_scroll(MOD_ROWS)
	case .UP:
		mod_scroll(-1)
	case .DOWN:
		mod_scroll(1)
	case .ESCAPE:
		if !m.searching {return false}
		mod_search_end()
		m.n, m.first = 0, 0
	case .BACKSPACE:
		if m.searching {m.n = max(0, m.n - 1); m.first = 0}
	case .RETURN:
		mod_search_end()
	case .F:
		if e.key.mod & sdl.KMOD_CTRL != {} {m.searching = true; begin_typing(desk.window)}
	}
	return true
}

mod_selector_panel :: proc(r: ^sdl.Renderer, x, y, w: int) {
	m := &mod_selector
	filtered := mod_results()
	_, total := mod_draft()

	count := min(MOD_ROWS, len(filtered) - m.first)
	query := string(m.filter[:m.n])
	b := Region{x, y, w - 143, 33}
	dialog_rect(r, b.x, b.y, b.w, b.h, Edge)
	if register(b, .Mod_List, MOD_SEARCH) ||
	   m.searching {dialog_rect(r, b.x, b.y, b.w, b.h, Accent, true)}
	icon(r, x + 9, y + 8, .Search, Soft)
	ui_text(
		r,
		x + 36,
		y + 7,
		query if query != "" else "Search name or folder",
		Ink if query != "" else Dim,
		false,
		b.w - 46,
	)
	button(r, {x + w - 132, y, 132, 33}, .Folder, "Add folder", .Mod_List, false, true, MOD_ADD)
	if count == 0 {
		label := "No matching mods" if m.n > 0 else "No mods found. Add a local mod folder."
		ui_text(r, x + 8, y + 63, label, Soft)
	}
	hint := m.notice
	for row, i in filtered[m.first:m.first + count] {
		item := m.folders[row]
		top := y + 42 + i * 36
		hover := register({x, top, w, 34}, .Mod_List, row)
		if hover || item.enabled {dialog_rect(r, x, top, w, 34, Raised if hover else Chosen)}
		dialog_rect(r, x + 8, top + 9, 16, 16, Accent if item.enabled else Dim, true)
		if item.enabled {icon(r, x + 8, top + 9, .Check, Accent)}
		draw_mod_icon(r, row, i, x + 34, top + 4)
		ui_text(r, x + 70, top + 8, item.title, Ink, false, w - 290)
		ui_text(
			r,
			x + w - 209,
			top + 8,
			os.base(os.dir(item.path)) if item.origin == "Workshop" else "",
			Dim,
			false,
			114,
		)
		ui_text(
			r,
			x + w - 93,
			top + 8,
			item.origin,
			Gold if item.origin == "Unavailable" else Soft,
		)
		if hover {hint = item.path}
	}
	if hint == "" {hint = fmt.tprintf("%d of %d enabled", total, len(m.folders))}
	ui_text(r, x + 4, y + 266, hint, Gold if m.notice != "" else Soft, false, w - 8)
	mod_page_button(r, x, y + 287, "Previous", MOD_PREV, m.first > 0)
	mod_page_button(r, x + 88, y + 287, "Next", MOD_NEXT, m.first + count < len(filtered))
	if count >
	   0 {ui_text(r, x + 184, y + 294, fmt.tprintf("%d-%d of %d", m.first + 1, m.first + count, len(filtered)), Soft)}
}

mod_page_button :: proc(r: ^sdl.Renderer, x, y: int, label: string, arg: int, enabled: bool) {
	if enabled && register({x, y, 84, 32}, .Mod_List, arg) {dialog_rect(r, x, y, 84, 32, Raised)}
	ui_text(r, x + 42 - ui_width(label) / 2, y + 7, label, Soft if enabled else Dim)
}

mod_footer :: proc(r: ^sdl.Renderer, x, y, w: int) {
	paths, total := mod_draft()
	dirty := total > MOD_LIMIT || paths != mod_selector.saved
	button(r, {x + 16, y, 132, 32}, .Cross, "Clear all", .Reset_Options, false, total != 0)
	button(r, {x + w - 240, y, 88, 32}, .Cross, "Cancel" if dirty else "Close", .Close)
	button(r, {x + w - 145, y, 126, 32}, .Check, "Apply mods", .Mod_List, dirty, dirty, MOD_APPLY)
}
