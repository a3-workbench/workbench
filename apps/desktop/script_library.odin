// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/sqf"
import "core:fmt"
import sdl "vendor:sdl3"

script_match :: proc(spec: sqf.Definition, q: string) -> bool {
	return(
		matches(spec.label, q) ||
		matches(sqf.categories[spec.category], q) ||
		matches(spec.before, q) ||
		matches(spec.after, q) \
	)
}

Script_Choice :: struct {
	group:  sqf.Category,
	header: bool,
	kind:   sqf.Kind,
}

script_library :: proc(r: ^sdl.Renderer, s: ^Script_View, g: Script_Layout) {
	query := string(s.filter.editor.data[:])
	buf: [len(sqf.library) + len(sqf.categories)]Script_Choice
	count := 0
	for _, group in sqf.categories {
		header := count
		buf[count] = {group, true, .Hint}
		count += 1
		if query == "" && (s.collapsed || group != s.category) {continue}
		for spec, kind in sqf.library {
			if spec.category != group || !script_match(spec, query) {continue}
			buf[count] = {group, false, kind}
			count += 1
		}
		if count == header + 1 {count -= 1}
	}
	b := g.library
	step := clamp(b.h / 17, 24, 34)
	rows := b.h / step
	s.library_scroll = clamp(s.library_scroll, 0, max(0, count - rows))
	if r != nil {
		script_field(r, g.filter, &s.filter.editor, s.searching)
		if query == "" &&
		   !s.searching {ui_text(r, g.filter.x + 9, g.filter.y + 7, "Find node", Soft); keycap(r, g.filter.x + g.filter.w - 6, g.filter.y + 5, "Ctrl F")}
		if count == 0 {ui_text(r, b.x + 16, b.y + 10, "No matching nodes", Soft, false, b.w - 20)}
		if count >
		   rows {dialog_rect(r, b.x + b.w - 3, b.y + b.h * s.library_scroll / count, 2, b.h * rows / count, Dim)}
	}
	for i in s.library_scroll ..< min(s.library_scroll + rows, count) {
		entry := buf[i]
		box := Region{b.x + 4, b.y + (i - s.library_scroll) * step, b.w - 8, step}
		if r == nil {
			if !inside(box) {continue}
			if entry.header {
				s.collapsed = entry.group == s.category && !s.collapsed && query == ""
				s.category = entry.group
				s.library_scroll = 0
				script_input(&s.filter.editor, "")
			} else {script_add(s, entry.kind); reveal_node(s, g)}
			return
		}
		library_row(r, s, box, entry, query != "")
	}
}

library_row :: proc(
	r: ^sdl.Renderer,
	s: ^Script_View,
	b: Region,
	e: Script_Choice,
	filtered: bool,
) {
	top := b.y + (b.h - 18) / 2
	if e.header {
		expanded := filtered || (!s.collapsed && s.category == e.group)
		if expanded || inside(b) {dialog_rect(r, b.x, b.y, b.w, b.h - 1, Raised)}
		icon(r, b.x + 5, top + 1, .Minus if expanded else .Plus, Soft)
		ui_text(r, b.x + 30, top, sqf.categories[e.group], Ink, true, b.w - 60)
		total := 0
		for spec in sqf.library {if spec.category == e.group {total += 1}}
		if !filtered {ui_text(r, b.x + b.w - 25, top, fmt.tprintf("%d", total), Dim)}
	} else {
		if inside(b) {dialog_rect(r, b.x, b.y, b.w, b.h, Chosen)}
		dialog_rect(r, b.x + 13, b.y, 1, b.h, Border)
		icon(r, b.x + 27, top + 1, node_icons[e.kind], Accent)
		ui_text(r, b.x + 51, top, sqf.library[e.kind].label, Ink, false, b.w - 54)
	}
}
