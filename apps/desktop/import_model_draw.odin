// SPDX-License-Identifier: MPL-2.0
package main

import "core:os"
import sdl "vendor:sdl3"

import_boxes :: proc() -> [5]Region {
	x, y := (desk.w - 560) / 2, (desk.h - 388) / 2
	return {
		{x + 20, y + 156, 520, 32},
		{x + 20, y + 224, 520, 32},
		{x + 20, y + 334, 92, 34},
		{x + 239, y + 334, 132, 34},
		{x + 380, y + 334, 160, 34},
	}
}

import_field :: proc(r: ^sdl.Renderer, b: Region, i: int) {
	f := &importer.fields[i]
	focused := i == importer.focus && importer.worker == nil && !importer.complete
	labels := [2]string{"Texture    .paa", "Material    .rvmat"}
	ui_text(r, b.x, b.y - 24, labels[i], Ink, true)
	dialog_rect(r, b.x, b.y, b.w, b.h, Edge)
	dialog_rect(r, b.x, b.y, b.w, b.h, Accent if focused else Border, true)
	if len(f.data) ==
	   0 {ui_text(r, b.x + 12, b.y + 7, "Optional addon-relative path", Dim); return}
	text := string(f.data[:])
	start := 0
	for start < f.caret &&
	    ui_width(text[start:f.caret]) > b.w - 24 {start = attribute_step(f, start, 1)}
	if focused {
		x := b.x + 10 + ui_width(text[start:f.caret])
		anchor := b.x + 10 + min(b.w - 20, ui_width(text[start:max(f.mark, start)]))
		if x != anchor {dialog_rect(r, min(x, anchor), b.y + 6, abs(anchor - x), 20, Chosen)}
		dialog_rect(r, x, b.y + 6, 1, 20, Accent)
	}
	ui_text(r, b.x + 10, b.y + 7, text[start:], Ink, false, b.w - 20)
}

draw_import :: proc(r: ^sdl.Renderer) {
	m := &importer
	if !m.active {return}
	poll_import()
	x, y := (desk.w - 560) / 2, (desk.h - 388) / 2
	dialog_rect(r, x + 4, y + 5, 560, 388, Edge)
	dialog_rect(r, x, y, 560, 388, Pane)
	dialog_rect(r, x, y, 560, 388, Border, true)
	icon(r, x + 20, y + 18, .Box, Accent)
	ui_text(r, x + 46, y + 17, "Import model", Ink, true)
	dialog_rect(r, x + 20, y + 48, 520, 1, Border)
	ui_text(r, x + 20, y + 62, "Source", Soft)
	ui_text(r, x + 100, y + 62, os.base(m.source), Ink, true, 440)
	ui_text(r, x + 20, y + 90, "Output", Soft)
	ui_text(r, x + 100, y + 90, os.base(m.output), Ink, false, 440)
	ui_text(r, x + 20, y + 269, "Blender writes a new MLOD beside the source file.", Soft)
	message := m.message if m.message != "" else "Convert only files you trust."
	color := Accent if m.complete else Gold
	ui_text(r, x + 20, y + 294, message, color, false, 520)
	names := [5]string{"", "", "Cancel", "Preview OBJ", "Convert to P3D"}
	if m.complete {names[2] = "Close"; names[3] = "Preview P3D"}
	icons := [5]Icon{.Image, .File, .Cross, .Eye, .Save}
	for b, i in import_boxes() {
		if i < 2 {import_field(r, b, i); continue}
		if i == 3 && !m.complete && !m.obj || i == 4 && m.complete {continue}
		primary := i == 4 || i == 3 && m.complete
		bg := Chosen if primary else Raised
		if m.worker == nil && inside(b) {bg = Border}
		fg := Accent if primary else Ink
		if m.worker != nil {fg = Dim}
		dialog_rect(r, b.x, b.y, b.w, b.h, bg)
		icon(r, b.x + 10, b.y + 9, icons[i], fg)
		ui_text(r, b.x + 34, b.y + 8, names[i], fg, primary, b.w - 40)
	}
}
