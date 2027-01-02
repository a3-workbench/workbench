// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import sdl "vendor:sdl3"

layout_sketch :: proc(r: ^sdl.Renderer, x, y: int, p: View_Profile) {
	dialog_rect(r, x, y, 70, 40, Edge)
	left, right := 0, 0
	if !p.full && !p.hide_left && !p.docks.detached[.Entities] {left = p.left / 19}
	if !p.full && !p.hide_right && !p.docks.detached[.Inspector] {right = p.right / 19}
	if p.docks.swapped {left, right = right, left}
	if left > 0 {dialog_rect(r, x + 2, y + 2, left, 36, Border)}
	if right > 0 {dialog_rect(r, x + 68 - right, y + 2, right, 36, Border)}

	w := 62 - left - right
	l := x + 4 + left
	dialog_rect(r, l, y + 2, w, 36, Chosen)
	if p.mode == 2 {dialog_rect(r, l + w / 2, y + 2, 2, 36, Edge)}
	if p.docks.detached[.Entities] ||
	   p.docks.detached[.Inspector] {icon(r, l + (w - 16) / 2, y + 12, .Maximize, Accent)} else if p.mode == 1 {icon(r, l + (w - 16) / 2, y + 12, .Camera, Accent)}
}

layout_panel :: proc(r: ^sdl.Renderer, x, y, w: int) {
	d := &profile_draft
	for p, i in profiles {
		top := y + i * 66
		if i > 0 {dialog_rect(r, x, top, w, 1, Border)}
		layout_sketch(r, x, top + 12, p)
		if d.slot == i + 1 {
			dialog_rect(r, x + 84, top + 13, w - 100, 38, Chosen if d.replace else Edge)
			dialog_rect(r, x + 84, top + 13, w - 100, 38, Accent, true)
			name := string(d.text[:d.n])
			ui_text(r, x + 95, top + 23, name, Ink)
			if !d.replace {dialog_rect(r, x + 97 + ui_width(name), top + 23, 1, 18, Accent)}
			continue
		}
		title := p.name; ui_text(r, x + 86, top + 11, string(title[:p.length]), Ink, true, w - 334)
		ui_text(
			r,
			x + 86,
			top + 34,
			fmt.tprintf("Alt %d     %s", i + 1, profile_labels[p.mode]),
			Soft,
		)
		button(r, {x + w - 240, top + 16, 82, 32}, .Layout, "Load", .Layout_Load, false, true, i)
		button(r, {x + w - 154, top + 16, 107, 32}, .Save, "Save as", .Layout_Save, false, true, i)
		button(r, {x + w - 40, top + 16, 36, 32}, .Rotate, "", .Layout_Reset, false, true, i)
	}
	label := "Save as stores panel sides, popouts, view, grid and minimap."
	if d.slot != 0 {label = "Enter replaces this layout. Escape cancels."}
	ui_text(r, x, y + 277, label, Soft, false, w)
}
