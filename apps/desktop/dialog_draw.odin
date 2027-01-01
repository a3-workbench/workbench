// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/dialog"
import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

D_Text :: Ink
D_Muted :: Soft
D_Accent :: Accent

dialog_color :: proc(r: ^sdl.Renderer, color: int) {
	rgb := theme_color(color)
	sdl.SetRenderDrawColor(r, u8(rgb >> 16), u8(rgb >> 8), u8(rgb), 255)
}

dialog_rect :: proc(r: ^sdl.Renderer, x, y, w, h, color: int, outline := false) {
	rect := sdl.FRect{f32(x), f32(y), f32(w), f32(h)}
	dialog_color(r, color)
	if outline {sdl.RenderRect(r, &rect)} else {sdl.RenderFillRect(r, &rect)}
}


dialog_control :: proc(e: ^Dialog_Editor, r: ^sdl.Renderer, w: ^dialog.Widget, selected: bool) {
	b := dialog_widget_bounds(e, w)
	x, y, width, height := b.x, b.y, b.w, b.h
	switch w.kind {
	case .Button:
		dialog_rect(r, x, y, width, height, Chosen if selected else 0x38434E)
	case .Edit:
		dialog_rect(r, x, y, width, height, Edge)
	case .Label:
	}
	dialog_rect(r, x, y, width, height, Accent if selected else 0x54606B, true)
	caption := dialog.label(w)
	offset := 8
	bold := w.kind == .Button
	if bold {offset = max(8, (width - ui_width(caption, true)) / 2)}
	ui_text(r, x + offset, y + (height - 18) / 2, caption, Ink, bold, width - 16)
}

dialog_toolbar :: proc(e: ^Dialog_Editor, r: ^sdl.Renderer) {
	dialog_rect(r, 0, 0, 1080, 36, Edge)
	brand(r, 13, 8)
	ui_text(r, 43, 9, "Workbench", Ink, true)
	icon(r, 182, 10, .Layout, Soft)
	ui_text(r, 205, 9, "Dialog editor", Soft)
	ui_text(r, 380, 9, os.base(e.path), Ink, false, 350)
	if e.doc != e.saved {ui_text(r, 744, 9, "Modified", Gold)}
	dialog_rect(r, 0, 36, 838, 39, Pane)
	actions := [8]Icon{.Plus, .Plus, .Plus, .Undo, .Redo, .Trash, .Save, .File}
	titles := []string {
		"Label",
		"Button",
		"Edit box",
		"Undo",
		"Redo",
		"Delete",
		"Save",
		"Export HPP",
	}
	for title, i in titles {
		x, width := dialog_button(i)
		enabled := dialog_enabled(e, i)
		hover := enabled && dialog_toolbar_hit(e.mouse_x, e.mouse_y) == i
		fg := Ink if enabled else Dim
		if i == 7 && enabled {
			dialog_rect(r, x, 40, width, 31, 0x326154 if hover else Chosen)
			fg = Accent
		} else if hover {dialog_rect(r, x, 40, width, 31, Border)}
		icon(r, x + 8, 47, actions[i], fg)
		ui_text(r, x + 31, 46, title, fg)
	}
	dialog_rect(r, 310, 44, 1, 22, Border)
	dialog_rect(r, 594, 44, 1, 22, Border)
}

dialog_caption :: proc(e: ^Dialog_Editor, r: ^sdl.Renderer, w: ^dialog.Widget) {
	ui_text(r, 856, 228, "Caption", Soft)
	if !e.editing {ui_text(r, 1042, 228, "F2", Soft)}
	dialog_rect(r, 856, 252, 206, 32, Edge)
	focus := e.editing || dialog_caption_hit(e.mouse_x, e.mouse_y)
	dialog_rect(r, 856, 252, 206, 32, Accent if focus else Border, true)
	text := dialog.label(w)
	if e.editing {
		for ui_width(text) > 184 {text = text[1:]}
		dialog_rect(r, 866 + ui_width(text), 260, 1, 16, Accent)
	}
	ui_text(r, 866, 259, text, Ink, false, 186)
}

dialog_inspector :: proc(e: ^Dialog_Editor, r: ^sdl.Renderer) {
	dialog_rect(r, 838, 36, 242, 548, Pane)
	dialog_rect(r, 838, 36, 1, 548, Edge)
	icon(r, 856, 48, .Settings, Soft)
	ui_text(r, 880, 47, "Properties", Ink, true)
	dialog_rect(r, 839, 74, 241, 1, Edge)
	if e.index >= 0 {
		w := &e.doc.items[e.index]
		ui_text(r, 856, 90, dialog.Base[w.kind], Ink, true)
		ui_text(r, 982, 90, fmt.tprintf("IDC %d", w.id), Soft)
		labels := [4]string{"X", "Y", "Width", "Height"}
		values := [4]int{w.x, w.y, w.w, w.h}
		for label, i in labels {
			x, y := 856 + (i % 2) * 108, 124 + (i / 2) * 47
			ui_text(r, x, y, label, Soft)
			ui_text(r, x, y + 19, fmt.tprintf("%d", values[i]), Ink, true)
		}
		dialog_caption(e, r, w)
	} else {
		ui_text(r, 856, 96, "No selection", Soft)
		if e.doc.count > 0 {ui_text(r, 856, 125, "Tab selects the next control.", Soft)}
	}
	dialog_rect(r, 839, 304, 241, 1, Edge)
	icon(r, 856, 317, .Layers, Soft)
	ui_text(r, 880, 316, "Controls", Ink, true)
	count := fmt.tprintf("%d of 48", e.doc.count)
	ui_text(r, 1062 - ui_width(count), 316, count, Soft)
	dialog_list(e, r)
}

dialog_list :: proc(e: ^Dialog_Editor, r: ^sdl.Renderer) {
	first := e.scroll
	for i in first ..< min(first + 8, e.doc.count) {
		w := &e.doc.items[i]
		y := 344 + 29 * (i - first)
		selected := i == e.index
		if selected || dialog_row(e, e.mouse_x, e.mouse_y) == i {
			dialog_rect(r, 839, y, 241, 29, Chosen if selected else Raised)
			if selected {dialog_rect(r, 839, y, 3, 29, Accent)}
		}
		fg := Accent if selected else Ink
		ui_text(r, 856, y + 5, fmt.tprintf("%d", w.id), Soft)
		text := dialog.label(w)
		if text == "" {text = dialog.Base[w.kind]}
		ui_text(r, 912, y + 5, text, fg, false, 147)
	}
	if e.doc.count > 8 {
		dialog_rect(r, 1074, 344 + 232 * first / e.doc.count, 3, 232 * 8 / e.doc.count, Dim)
	}
}

dialog_canvas :: proc(e: ^Dialog_Editor, r: ^sdl.Renderer) {
	canvas := dialog_bounds(e)
	dialog_rect(r, canvas.x, canvas.y, canvas.w, canvas.h, 0x1C2126)
	for i in 0 ..= dialog.Width {dialog_rect(r, canvas.x + i * canvas.w / dialog.Width, canvas.y, 1, canvas.h, 0x323B43 if i % 5 == 0 else 0x272E35)}
	for i in 0 ..= dialog.Height {dialog_rect(r, canvas.x, canvas.y + i * canvas.h / dialog.Height, canvas.w, 1, 0x323B43 if i % 5 == 0 else 0x272E35)}
	dialog_rect(r, canvas.x - 1, canvas.y - 1, canvas.w + 2, canvas.h + 2, Border, true)
	for i in 0 ..< e.doc.count {dialog_control(e, r, &e.doc.items[i], e.index == i)}
	if e.index >= 0 {
		b := dialog_widget_bounds(e, &e.doc.items[e.index])
		dialog_rect(r, b.x, b.y, b.w, b.h, Accent, true)
		dialog_rect(r, b.x + b.w - 10, b.y + b.h - 10, 10, 10, Accent)
	}
	if e.doc.count == 0 {
		hint := "Add a label, button or edit box from the toolbar."
		ui_text(r, 424 - ui_width(hint) / 2, 296, hint, Soft)
	}
}

dialog_draw :: proc(e: ^Dialog_Editor, r: ^sdl.Renderer) -> bool {
	dialog_color(r, Edge)
	if !sdl.RenderClear(r) {return false}
	dialog_toolbar(e, r)
	dialog_canvas(e, r)
	dialog_inspector(e, r)
	dialog_fields(e, r)
	dialog_rect(r, 0, 584, 1080, 28, Pane)
	line := e.status
	if line ==
	   "" {line = "Ctrl S   Save layout        Ctrl E   Export HPP        Ctrl Z   Undo        Ctrl Y   Redo"}
	ui_text(r, 24, 589, line, Soft if e.status == "" else Accent, false, 804)
	ui_text(r, 856, 589, "Safe zone    80 × 45", Soft)
	return sdl.RenderPresent(r)
}
