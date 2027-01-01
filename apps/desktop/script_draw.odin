// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/sqf"
import "core:fmt"
import sdl "vendor:sdl3"

Script_Layout :: struct {
	box, close, audience, reset, focus, steps, preview, editor, filename, copy, save: Region,
	buttons:                                                                          [sqf.Kind]Region,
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
	side := clamp(width / 7, 112, 166)
	right := clamp(width * 28 / 100, 218, 340)
	cat := clamp((height - 215) / 10, 18, 38)
	for &b, i in g.buttons {
		gap := 34 if i >= .Hour else (17 if i >= .Wait else 0)
		b = {x + 10, y + 98 + int(i) * cat + gap, side - 16, cat - 2}
	}
	g.steps = {x + side + 4, y + 52, width - side - right - 8, height - 133}
	rx := x + width - right
	g.editor = {rx + 12, y + 126, right - 26, 34}
	g.arrange = {
		{rx + 12, y + 172, 76, 30},
		{rx + 91, y + 172, 76, 30},
		{rx + right - 46, y + 172, 32, 30},
	}
	g.preview = {rx + 12, y + 252, right - 26, height - 345}
	g.reset = {x + side + 16, y + 10, 96, 32}
	g.focus = {g.reset.x + 99, y + 10, 83, 32}
	g.filename = {x + 16, y + height - 69, width - 254, 32}
	g.copy = {x + width - 230, y + height - 69, 96, 32}
	g.save = {x + width - 128, y + height - 69, 112, 32}
	return g
}

script_click :: proc(v: ^Preview, s: ^Script_View, g: Script_Layout) {
	for b, kind in g.buttons {
		if inside(b) {script_add(s, kind); reveal_node(s, g); return}
	}
	for b, i in g.arrange {
		if inside(b) {
			delta := [3]int{-1, 1, 0}
			script_reorder(s, delta[i])
			reveal_node(s, g)
			return
		}
	}
	switch {
	case inside(g.close):
		hide_script()
	case inside(g.copy):
		script_copy(s)
	case inside(g.save):
		script_save(v, s)
	case inside(g.steps):
		begin_graph(s, g, desk.x, desk.y, false)
	case inside(g.reset):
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
		ui_text(r, b.x + 10, b.y + 10, "Add a valid sequence to preview.", Soft, false, b.w - 20)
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
	ui_text(r, g.box.x + 17, g.box.y + 67, "Add node", Soft, true)
	for b, kind in g.buttons {
		if inside(b) {dialog_rect(r, b.x, b.y, b.w, b.h, Chosen)}
		if kind == .Wait || kind == .Hour {dialog_rect(r, b.x, b.y - 9, b.w, 1, Border)}
		icon(r, b.x + 7, b.y + (b.h - 16) / 2, node_icons[kind], Accent)
		ui_text(r, b.x + 31, b.y + (b.h - 18) / 2, script_labels[kind], Ink, false, b.w - 34)
		if inside(b) && b.w > 127 {icon(r, b.x + b.w - 21, b.y + (b.h - 16) / 2, .Plus, Accent)}
	}
	if len(s.blocks) == 0 {return}
	kind := s.blocks[s.row].kind
	label := "Message"
	#partial switch kind {
	case .Wait, .Fade_In, .Fade_Out:
		label = "Duration in seconds"
	case .Hour:
		label = "Hour of day (0 to 23.99)"
	case .Overcast, .Rain, .Fog:
		label = "Intensity (0 to 1)"
	}
	e := g.editor
	icon(r, e.x, e.y - 59, node_icons[kind], Accent)
	ui_text(r, e.x + 26, e.y - 60, script_labels[kind], Ink, true)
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
	ui_text(r, b.x + 44, b.y + 15, "SQF graph", Ink, true)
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
	if len(s.blocks) > 0 {script_field(r, g.editor, &s.editor.editor, !s.filename)}
	script_field(r, g.filename, &s.name.editor, s.filename)
	script_button(r, g.copy, "Copy SQF")
	script_button(r, g.save, "Export", true)
	label := "Drag nodes to arrange. Drag an output to a node to change order. Export creates a new script in the mission folder."
	if s.message != "" {label = s.message}
	ui_text(r, b.x + 16, b.y + b.h - 28, label, Soft, false, b.w - 32)
}
