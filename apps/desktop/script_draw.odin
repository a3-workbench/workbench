// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/sqf"
import "core:fmt"
import sdl "vendor:sdl3"

Script_Layout :: struct {
	graph_open, graph_save:                                                           Region,
	box, close, audience, reset, focus, steps, preview, editor, filename, copy, save: Region,
	library, filter:                                                                  Region,
	arrange:                                                                          [3]Region,
	rows:                                                                             int,
}

script_layout :: proc(w, h: int) -> Script_Layout {
	g: Script_Layout
	width, height := clamp(w - 48, 580, 1232), clamp(h - 54, 394, 780)
	x, y := (w - width) / 2, (h - height) / 2
	g.box = {x, y, width, height}
	g.rows = 8
	g.close = {x + width - 44, y + 10, 32, 32}
	g.audience = {x + width - 195, y + 10, 138, 32}
	side := clamp(width / 5, 148, 224)
	right := clamp(width * 28 / 100, 218, 340)
	g.filter = {x + 10, y + 63, side - 16, 32}
	g.library = {x + 2, y + 103, side, height - 186}
	g.steps = {x + side + 4, y + 52, width - side - right - 8, height - 133}
	rx := x + width - right
	g.editor = {rx + 12, y + 126, right - 26, 34}
	g.arrange = {
		{rx + 12, y + 172, 76, 30},
		{rx + 91, y + 172, 76, 30},
		{rx + right - 46, y + 172, 32, 30},
	}
	g.preview = {rx + 12, y + 252, right - 26, height - 345}
	g.reset = {x + min(side, 165) + 16, y + 10, 96, 32}
	g.focus = {g.reset.x + 99, y + 10, 83, 32}
	g.filename = {x + 16, y + height - 69, width - 254, 32}
	g.filename.w -= 180
	g.graph_open = {x + width - 410, y + height - 69, 66, 32}
	g.graph_save = {x + width - 338, y + height - 69, 102, 32}
	g.copy = {x + width - 230, y + height - 69, 96, 32}
	g.save = {x + width - 128, y + height - 69, 112, 32}
	return g
}

script_click :: proc(v: ^Preview, s: ^Script_View, g: Script_Layout) {
	s.searching = inside(g.filter)
	if s.searching {
		s.filter.editor.mark = 0
		s.filter.editor.caret = len(s.filter.editor.data)
		return
	}
	if inside(g.library) {script_library(nil, s, g); return}
	for b, i in g.arrange {
		if inside(b) {
			delta := [3]int{-1, 1, 0}
			script_reorder(s, delta[i])
			reveal_node(s, g)
			return
		}
	}
	switch {
	case inside(g.graph_open):
		choose_graph(s)
	case inside(g.graph_save):
		save_script_graph(v, s)
	case inside(g.close):
		hide_script()
	case inside(g.copy):
		script_copy(s)
	case inside(g.save):
		script_save(v, s)
	case inside(g.steps):
		begin_graph(s, g, desk.x, desk.y, false)
	case inside(g.reset):
		s.dirty = true
		s.graph = {}
		reveal_node(s, g)
	case inside(g.focus):
		s.graph.pan = {}
		reveal_node(s, g)
	case inside(g.audience):
		s.audience = sqf.Audience((int(s.audience) + 1) % 3)
		script_refresh(s)
	case inside(g.editor) || inside(g.filename):
		s.filename = inside(g.filename)
		b := &s.name.editor if s.filename else &s.editor.editor
		box := g.filename if s.filename else g.editor
		b.caret = attribute_hit(
			string(b.data[:]),
			attribute_window(b, box.w - 20),
			desk.x - box.x - 10,
		)
		b.mark = b.caret
	}
}

script_button :: proc(r: ^sdl.Renderer, b: Region, label: string, active := false) {
	fill := Border if inside(b) else (Chosen if active else Raised)
	dialog_rect(r, b.x, b.y, b.w, b.h, fill)
	ui_text(
		r,
		b.x + max(5, (b.w - ui_width(label)) / 2),
		b.y + (b.h - 18) / 2,
		label,
		Accent if active else Ink,
		false,
		b.w - 8,
	)
}

script_preview :: proc(r: ^sdl.Renderer, s: ^Script_View, b: Region) {
	ui_text(r, b.x, b.y - 31, "Generated SQF", Soft, true)
	dialog_rect(r, b.x, b.y, b.w, b.h, Edge)
	if s.source == "" {
		ui_text(r, b.x + 10, b.y + 10, fmt.tprintf("Node %02d", s.flow.row + 1), Gold)
		ui_text(r, b.x + 10, b.y + 35, s.flow.issue, Ink, false, b.w - 20)
		return
	}
	lines := attribute_lines(s.source, b.w - 56)
	defer delete(lines)
	rows := (b.h - 16) / 20
	s.code_scroll = clamp(s.code_scroll, 0, max(0, len(lines) - rows))
	for i in s.code_scroll ..< min(len(lines) - 1, s.code_scroll + rows) {
		y := b.y + 8 + (i - s.code_scroll) * 20
		line := lines[i]
		ui_text(r, b.x + 9, y, fmt.tprintf("%d", i + 1), Dim)
		ui_text(r, b.x + 43, y, s.source[line.start:line.end], Accent, false, b.w - 54)
	}
}

script_tools :: proc(r: ^sdl.Renderer, s: ^Script_View, g: Script_Layout) {
	script_library(r, s, g)
	if len(s.blocks) == 0 {return}
	kind := s.blocks[s.row].kind
	spec := sqf.library[kind]
	label := sqf.prompts[spec.arg]
	e := g.editor
	icon(r, e.x, e.y - 59, node_icons[kind], Accent)
	ui_text(r, e.x + 26, e.y - 60, spec.label, Ink, true, e.w - 98)
	ui_text(r, e.x + e.w - 70, e.y - 60, fmt.tprintf("%d / %d", s.row + 1, len(s.blocks)), Soft)
	ui_text(r, e.x, e.y - 25, label, Soft, false, e.w)
	for box, i in g.arrange {
		action := [3]string{"Earlier", "Later", ""}
		script_button(r, box, action[i])
		if i == 2 {icon(r, box.x + 8, box.y + 6, .Trash, Ink)}
	}
}

script_field :: proc(r: ^sdl.Renderer, b: Region, input: ^Attribute_Input, focus: bool) {
	dialog_rect(r, b.x, b.y, b.w, b.h, Edge)
	dialog_rect(r, b.x, b.y, b.w, b.h, Accent if focus else Border, true)
	draw_attribute_line(
		r,
		input,
		attribute_window(input, b.w - 20),
		b.x + 10,
		b.y + (b.h - 18) / 2,
		b.w - 20,
		focus,
		focus,
	)
}

draw_script :: proc(r: ^sdl.Renderer, w, h: int) {
	if !script_open() {return}
	s := &script_view
	g := script_layout(w, h)
	b := g.box
	desk.count = 0
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_BLEND)
	sdl.SetRenderDrawColor(r, 0, 4, 9, 112)
	sdl.RenderFillRect(r, nil)
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_NONE)
	dialog_rect(r, b.x, b.y, b.w, b.h, Pane)
	dialog_rect(r, b.x, b.y, b.w, b.h, Border, true)
	icon(r, b.x + 16, b.y + 16, .Command, Accent)
	ui_text(r, b.x + 44, b.y + 15, "SQF graph *" if s.dirty else "SQF graph", Ink, true)
	icon(r, g.close.x + 8, g.close.y + 8, .Cross, Ink)
	script_button(r, g.audience, script_audiences[s.audience], true)
	dialog_rect(r, b.x + 1, b.y + 51, b.w - 2, 1, Border)
	dialog_rect(r, b.x + 1, b.y + b.h - 81, b.w - 2, 1, Border)
	script_button(r, g.reset, "Auto layout")
	script_button(r, g.focus, "Focus")
	if b.w > 736 {ui_text(r, g.audience.x - 68, g.audience.y + 7, "Run on", Soft)}
	draw_graph(r, s, g)
	script_tools(r, s, g)
	script_preview(r, s, g.preview)
	if script_editable(
		s,
	) {script_field(r, g.editor, &s.editor.editor, !s.filename && !s.searching)}
	script_field(r, g.filename, &s.name.editor, s.filename && !s.searching)
	script_button(r, g.graph_open, "Open")
	script_button(r, g.graph_save, "Save graph", s.dirty)
	script_button(r, g.copy, "Copy SQF")
	script_button(r, g.save, "Export SQF", true)
	label := "Ctrl+O  Open graph     Ctrl+Shift+S  Save graph     Ctrl+S  Export SQF"
	if s.message != "" {label = s.message}
	ui_text(r, b.x + 16, b.y + b.h - 28, label, Soft, false, b.w - 32)
}
