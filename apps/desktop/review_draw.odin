// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import sdl "vendor:sdl3"

review_cell :: proc(
	r: ^sdl.Renderer,
	b: Region,
	pos: [3]f64,
	cmd: Command,
	i: int,
	selected: bool,
) {
	hover := register(b, cmd, i)
	dialog_rect(r, b.x, b.y, b.w, b.h, Chosen if selected else (Border if hover else Raised))
	if selected {icon(r, b.x + 7, b.y + 13, .Check, Accent)}
	label := fmt.tprintf("%.2f   %.2f   %.2f", pos.x, pos.y, pos.z)
	ui_text(r, b.x + 28, b.y + 12, label, Accent if selected else Ink, false, b.w - 31)
}

draw_review :: proc(v: ^Preview, r: ^sdl.Renderer) {
	desk.count = 0
	d := &v.review
	total := len(d.plan.moves)
	rows := min(review_rows(), max(1, total))
	first := min(d.first, max(0, total - rows))
	w, h := min(960, desk.w - 32), 158 + 58 * rows
	x, y := (desk.w - w) / 2, (desk.h - h) / 2
	dialog_rect(r, x - 2, y - 2, w + 4, h + 4, Edge)
	dialog_rect(r, x, y, w, h, Pane)
	dialog_rect(r, x, y, w, 40, Raised)
	ui_text(r, x + 16, y + 11, "Review external edits", Ink, true)
	button(r, {x + w - 36, y + 4, 32, 32}, .Cross, "", .Close)
	col := min(246, w / 4)
	cw := (w - col - 22) / 2
	tip := "Select a position for each entity. Coordinates in metres (east, height, north)."
	if d.plan.external_metadata {tip = "Other changes from disk are included. Choose positions (east, height, north)."}
	for i in first ..< min(total, first + rows) {
		m := d.plan.moves[i]
		top := y + 111 + 58 * (i - first)
		if desk.y < top || desk.y >= top + 44 || desk.x < x + 16 || desk.x >= x + w - 16 {continue}
		pos := m.original
		label := "Original"
		if desk.x >= x + col {pos = m.local; label = "Workbench"}
		if desk.x >= x + col + cw + 6 {pos = m.disk; label = "Disk"}
		tip = fmt.tprintf("%s     East %g     Height %g     North %g", label, pos.x, pos.y, pos.z)
	}
	ui_text(r, x + 16, y + 50, tip, Soft, false, w - 32)

	if total == 0 {
		ui_text(
			r,
			x + 16,
			y + 97,
			"No differing external positions. Save a copy to keep the combined changes.",
			Ink,
			false,
			w - 32,
		)
	} else {
		ui_text(r, x + 16, y + 80, "Entity", Soft, true)
		ui_text(r, x + col + 8, y + 80, "Workbench", Soft, true)
		ui_text(r, x + col + cw + 14, y + 80, "Disk", Soft, true)
	}
	for i in first ..< min(total, first + rows) {
		m := d.plan.moves[i]
		p := d.plan.points[m.index]
		top := y + 104 + 58 * (i - first)
		dialog_rect(r, x + 16, top, w - 32, 1, Border)
		ui_text(r, x + 16, top + 8, entity_name(p), Ink, true, col - 23)
		status :=
			"Choose" if m.choice == .Pending else ("Resolved" if m.original != m.local else "Moved")
		ui_text(
			r,
			x + 16,
			top + 30,
			fmt.tprintf("#%d    %s", p.id, status),
			Gold if m.choice == .Pending else Soft,
			false,
			col - 23,
		)
		review_cell(r, {x + col, top + 7, cw, 44}, m.local, .Review_Local, i, m.choice == .Local)
		review_cell(
			r,
			{x + col + cw + 6, top + 7, cw, 44},
			m.disk,
			.Review_External,
			i,
			m.choice == .Disk,
		)
	}
	review_footer(r, x, y + h - 42, w, total, first, rows, d.pending)
}

review_footer :: proc(r: ^sdl.Renderer, x, foot, w, total, first, rows, pending: int) {
	dialog_rect(r, x + 16, foot - 11, w - 32, 1, Border)
	if total > rows {
		button(r, {x + 12, foot, 32, 32}, .Minus, "", .Review_Page, false, first > 0, -rows)
		button(
			r,
			{x + 46, foot, 32, 32},
			.Plus,
			"",
			.Review_Page,
			false,
			first + rows < total,
			rows,
		)
		ui_text(
			r,
			x + 86,
			foot + 7,
			fmt.tprintf("%d–%d of %d", first + 1, first + rows, total),
			Soft,
		)
	}
	if pending >
	   0 {ui_text(r, x + max(16, w - 390), foot + 7, fmt.tprintf("%d unresolved", pending), Gold)}
	button(r, {x + w - 261, foot, 86, 32}, .Cross, "Cancel", .Close)
	button(
		r,
		{x + w - 172, foot, 160, 32},
		.Save,
		"Save merged copy",
		.Review_Save,
		pending == 0,
		pending == 0,
	)
}
