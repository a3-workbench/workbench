// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/sqf"
import "core:fmt"
import sdl "vendor:sdl3"

Script_Layout :: struct {
	box, close, audience, steps, preview, editor, filename, copy, save: Region,
	buttons:                                                            [sqf.Kind]Region,
	arrange:                                                            [3]Region,
	rows:                                                               int,
}

script_layout :: proc(w, h: int) -> Script_Layout {
	g: Script_Layout
	width := clamp(w - 32, 480, 950)
	g.rows = clamp((h - 377) / 32, 1, 13)
	height := 337 + g.rows * 32
	x, y := (w - width) / 2, (h - height) / 2
	g.box = {x, y, width, height}
	g.close = {x + width - 45, y + 8, 32, 32}
	g.audience = {x + width - 190, y + 8, 136, 32}
	for &b, i in g.buttons {
		bw := (width - 32) / 5
		b = {x + 16 + int(i) % 5 * bw, y + 51 + 34 * (int(i) / 5), bw - 3, 30}
	}
	left := (width - 48) * 44 / 100
	g.steps = {x + 16, y + 166, left, 32 * g.rows}
	g.preview = {x + 32 + left, y + 166, width - 48 - left, g.steps.h + 82}
	g.arrange = {
		{x + left - 114, y + 129, 36, 29},
		{x + left - 75, y + 129, 56, 29},
		{x + left - 16, y + 129, 32, 29},
	}
	g.editor = {x + 16, y + height - 127, left, 36}
	g.filename = {x + 16, y + height - 68, width - 254, 32}
	g.copy = {x + width - 230, y + height - 68, 96, 32}
	g.save = {x + width - 128, y + height - 68, 112, 32}
	return g
}

script_click :: proc(v: ^Preview, s: ^Script_View, g: Script_Layout) {
	for b, kind in g.buttons {
		if inside(b) {script_add(s, kind); s.scroll = max(0, len(s.blocks) - g.rows); return}
	}
	for b, i in g.arrange {
		if inside(b) {
			delta := [3]int{-1, 1, 0}
			script_reorder(s, delta[i])
			s.scroll = clamp(s.scroll, max(0, s.row - g.rows + 1), s.row)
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
		i := s.scroll + (desk.y - g.steps.y) / 32
		if i < len(s.blocks) {script_select(s, i)}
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

script_steps :: proc(r: ^sdl.Renderer, s: ^Script_View, g: Script_Layout) {
	b := g.steps
	ui_text(r, b.x, b.y - 31, "Sequence", Soft, true, b.w - 134)
	for box, i in g.arrange {
		label := [3]string{"Up", "Down", ""}
		script_button(r, box, label[i])
		if i == 2 {icon(r, box.x + 8, box.y + 6, .Trash, Ink)}
	}
	dialog_rect(r, b.x, b.y, b.w, b.h, Edge)
	for i in s.scroll ..< min(len(s.blocks), s.scroll + g.rows) {
		y := b.y + (i - s.scroll) * 32
		item := s.blocks[i]
		if i == s.row || inside({b.x, y, b.w, 32}) {
			dialog_rect(r, b.x, y, b.w, 32, Chosen if i == s.row else Raised)
		}
		ui_text(r, b.x + 10, y + 7, fmt.tprintf("%02d", i + 1), Soft)
		ui_text(r, b.x + 45, y + 7, script_labels[item.kind], Accent if sqf.valid(item) else Gold)
		ui_text(r, b.x + 138, y + 7, item.value, Ink, false, b.w - 148)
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
	ui_text(r, b.x, g.editor.y - 25, label, Soft, false, b.w)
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
	ui_text(r, b.x + 44, b.y + 15, "SQF sequence", Ink, true)
	icon(r, g.close.x + 8, g.close.y + 8, .Cross, Ink)
	script_button(r, g.audience, script_audiences[s.audience], true)
	for button, kind in g.buttons {script_button(r, button, script_labels[kind])}
	script_steps(r, s, g)
	script_preview(r, s, g.preview)
	script_field(r, g.editor, &s.editor.editor, !s.filename)
	script_field(r, g.filename, &s.name.editor, s.filename)
	script_button(r, g.copy, "Copy SQF")
	script_button(r, g.save, "Export", true)
	label := "Export creates a new file in the mission folder. Run with execVM."
	if s.message != "" {label = s.message}
	ui_text(r, b.x + 16, b.y + b.h - 28, label, Soft, false, b.w - 32)
}
