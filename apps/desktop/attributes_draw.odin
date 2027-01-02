// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:strings"
import sdl "vendor:sdl3"

Attributes_Layout :: struct {
	box, close, search, list, editor, apply: Region,
	rows, lines:                             int,
}

attributes_layout :: proc(w, h: int) -> Attributes_Layout {
	g: Attributes_Layout
	g.lines = clamp((h - 220) / 98, 2, 6)
	g.rows = clamp((h - 302 - g.lines * 20) / 30, 1, 13)
	width := min(856, max(240, w - 36))
	height := 252 + 30 * g.rows + 20 * g.lines
	x, y := (w - width) / 2, (h - height) / 2
	g.box = {x, y, width, height}
	g.close = {x + width - 48, y + 8, 34, 32}
	g.search = {x + 18, y + 48, width - 36, 34}
	g.list = {x + 18, y + 119, width - 36, g.rows * 30}
	g.editor = {x + 18, g.list.y + g.list.h + 47, width - 36, 16 + 20 * g.lines}
	g.apply = {x + width - 124, y + height - 50, 106, 32}
	return g
}

Attribute_Line :: struct {
	start, end: int,
}

attribute_advance :: proc(data: string, i: int) -> int {
	j := i + 1
	for j < len(data) && data[j] & 0xc0 == 0x80 {j += 1}
	return ui_width(data[i:j])
}

attribute_lines :: proc(data: string, width: int) -> [dynamic]Attribute_Line {
	rows: [dynamic]Attribute_Line
	start, x := 0, 0
	for c, i in data {
		next := attribute_advance(data, i)
		if c == '\n' || x + next > width && i > start {
			append(&rows, Attribute_Line{start, i})
			x = 0
			start = i
			if c == '\n' {start += 1; continue}
		}
		x += next
	}
	append(&rows, Attribute_Line{start, len(data)})
	return rows
}

attribute_line_index :: proc(lines: []Attribute_Line, caret: int) -> int {
	for line, i in lines {if line.start > caret {return max(0, i - 1)}}
	return len(lines) - 1
}

attribute_hit :: proc(data: string, line: Attribute_Line, offset: int) -> int {
	x := 0
	for _, i in data[line.start:line.end] {
		w := attribute_advance(data, line.start + i)
		if x + w / 2 >= offset {return line.start + i}
		x += w
	}
	return line.end
}

// Keep the insertion point visible without splitting a UTF-8 character.
attribute_window :: proc(b: ^Attribute_Input, width: int) -> Attribute_Line {
	start := b.caret
	remaining := width - 16
	for start > 0 {
		prev := attribute_step(b, start, -1)
		remaining -= ui_width(string(b.data[prev:start]))
		if remaining < 0 {break}
		start = prev
	}
	return {start, len(b.data)}
}

attribute_vertical :: proc(a: ^Attribute_Panel, down, shift: bool) {
	b := &a.editor
	text := string(b.data[:])
	lines := attribute_lines(text, attributes_layout(desk.w, desk.h).editor.w - 20)
	defer delete(lines)
	i := attribute_line_index(lines[:], b.caret)
	x := ui_width(text[lines[i].start:b.caret])
	row := clamp(i + (1 if down else -1), 0, len(lines) - 1)
	b.caret = attribute_hit(text, lines[row], x)
	if !shift {b.mark = b.caret}
}

attribute_pointer :: proc(a: ^Attribute_Panel, g: Attributes_Layout, drag: bool) {
	b := &a.search if a.searching else &a.editor
	data := string(b.data[:])
	if a.searching {
		b.caret = attribute_hit(
			data,
			attribute_window(b, g.search.w - 48),
			desk.x - g.search.x - 36,
		)
	} else {
		lines := attribute_lines(data, g.editor.w - 20)
		defer delete(lines)
		row := clamp(a.first_line + (desk.y - g.editor.y - 8) / 20, 0, len(lines) - 1)
		b.caret = attribute_hit(data, lines[row], desk.x - g.editor.x - 10)
	}
	if !drag {b.mark = b.caret}
	a.dragging = true
}

draw_attribute_line :: proc(
	r: ^sdl.Renderer,
	b: ^Attribute_Input,
	line: Attribute_Line,
	x, y, width: int,
	focus, caret: bool,
) {
	s := string(b.data[:])
	start, end := line.start, line.end
	if focus {
		lo := clamp(min(b.caret, b.mark), start, end)
		hi := clamp(max(b.caret, b.mark), start, end)
		left := min(width, ui_width(s[start:lo]))
		right := min(width, ui_width(s[start:hi]))
		if hi > lo {dialog_rect(r, x + left, y, right - left, 19, Chosen)}
		if caret {dialog_rect(r, x + min(width, ui_width(s[start:b.caret])), y, 1, 19, Accent)}
	}
	ui_text(r, x, y, s[start:end], Ink, false, width)
}

draw_attribute_editor :: proc(r: ^sdl.Renderer, a: ^Attribute_Panel, g: Attributes_Layout) {
	e := g.editor
	field := attribute_choice(a)
	dialog_rect(r, e.x, e.y, e.w, e.h, Edge)
	if field == nil {return}
	if field.path == "Attributes/unitPos" {draw_stance(r, a, e); return}
	label := "Number" if field.numeric else "Text"
	ui_text(r, e.x, e.y - 28, field.path, Ink, true, e.w - 78)
	ui_text(r, e.x + e.w - ui_width(label), e.y - 28, label, Soft)
	dialog_rect(r, e.x, e.y, e.w, e.h, Border if a.searching else Accent, true)
	b := &a.editor
	lines := attribute_lines(string(b.data[:]), e.w - 20)
	defer delete(lines)
	row := attribute_line_index(lines[:], b.caret)
	a.first_line = clamp(a.first_line, max(0, row + 1 - g.lines), row)
	for i in a.first_line ..< min(len(lines), a.first_line + g.lines) {
		draw_attribute_line(
			r,
			b,
			lines[i],
			e.x + 10,
			e.y + 8 + (i - a.first_line) * 20,
			e.w - 20,
			!a.searching,
			i == row,
		)
	}
}

draw_attribute_rows :: proc(r: ^sdl.Renderer, a: ^Attribute_Panel, g: Attributes_Layout) {
	list := g.list
	split := list.w * 49 / 100
	ui_text(r, list.x + 9, list.y - 25, "Property", Soft)
	ui_text(r, list.x + split, list.y - 25, "Value", Soft)
	total := fmt.tprintf("%d / %d", len(a.results), len(a.fields))
	ui_text(r, list.x + list.w - ui_width(total) - 8, list.y - 25, total, Soft)
	dialog_rect(r, list.x, list.y, list.w, list.h, Edge)
	if len(a.results) == 0 {ui_text(r, list.x + 10, list.y + 7, "No matching attributes", Soft)}
	for i in a.scroll ..< min(len(a.results), a.scroll + g.rows) {
		top := list.y + (i - a.scroll) * 30
		selected := i == a.row
		if selected || inside({list.x, top, list.w, 30}) {
			dialog_rect(r, list.x, top, list.w, 30, Chosen if selected else Raised)
		}
		if selected {dialog_rect(r, list.x, top, 3, 30, Accent)}
		field := a.fields[a.results[i]]
		name := "Stance" if field.path == "Attributes/unitPos" else field.path
		ui_text(r, list.x + 9, top + 6, name, Accent if selected else Ink, false, split - 19)
		line := field.value; if j := strings.index_byte(line, 10); j >= 0 {line = line[:j]}
		if field.value == "" {line = "Empty"}
		if field.path == "Attributes/unitPos" {line = stance_label(field.value)}
		ui_text(
			r,
			list.x + split,
			top + 6,
			line,
			Soft if field.value == "" else Ink,
			false,
			list.w - split - 12,
		)
	}
	if len(a.results) > g.rows {
		size := max(12, list.h * g.rows / len(a.results))
		y := list.y + (list.h - size) * a.scroll / (len(a.results) - g.rows)
		dialog_rect(r, list.x + list.w - 4, y, 3, size, Soft)
	}
}

draw_attributes :: proc(r: ^sdl.Renderer, w, h: int) {
	if !attributes_open() {return}
	desk.count = 0
	a := &attribute_panel
	g := attributes_layout(w, h)
	box := g.box
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_BLEND)
	sdl.SetRenderDrawColor(r, 0, 4, 9, 112)
	sdl.RenderFillRect(r, nil)
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_NONE)
	dialog_rect(r, box.x, box.y, box.w, box.h, Pane)
	dialog_rect(r, box.x, box.y, box.w, box.h, Border, true)
	icon(r, box.x + 19, box.y + 16, .Settings, Accent)
	ui_text(r, box.x + 46, box.y + 15, "Entity attributes", Ink, true)
	ui_text(r, box.x + 190, box.y + 15, fmt.tprintf("ID %d", a.id), Soft)
	icon(r, g.close.x + 9, g.close.y + 8, .Cross, Accent if inside(g.close) else Soft)
	s := g.search
	dialog_rect(r, s.x, s.y, s.w, s.h, Edge)
	dialog_rect(r, s.x, s.y, s.w, s.h, Accent if a.searching else Border, true)
	icon(r, s.x + 10, s.y + 9, .Search, Soft)
	if len(a.search.data) ==
	   0 {ui_text(r, s.x + 39, s.y + 8, "Filter properties and values", Soft)}
	draw_attribute_line(
		r,
		&a.search,
		attribute_window(&a.search, s.w - 48),
		s.x + 36,
		s.y + 8,
		s.w - 48,
		a.searching,
		true,
	)
	draw_attribute_rows(r, a, g)
	draw_attribute_editor(r, a, g)
	button := g.apply
	enabled := attribute_modified(a)
	dialog_rect(r, button.x, button.y, button.w, 32, Chosen if enabled else Raised)
	icon(r, button.x + 17, button.y + 8, .Check, Accent if enabled else Dim)
	ui_text(r, button.x + 41, button.y + 7, "Apply", Accent if enabled else Dim, true)
	message := a.message
	if message == "" {
		message =
			"Left or Right to choose    Enter to apply" if stance_active(a) else "Enter to edit    Ctrl F to search    Esc to close" if a.searching else "Enter to apply    Shift Enter for a new line    Esc to cancel"
	}
	ui_text(
		r,
		box.x + 18,
		button.y + 7,
		message,
		Gold if a.message != "" else Soft,
		false,
		box.w - 155,
	)
}
