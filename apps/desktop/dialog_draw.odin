// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/dialog"
import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

D_Text :: 0xE9EDF0
D_Muted :: 0xABB6C4
D_Accent :: 0x87C8FF

dialog_color :: proc(r: ^sdl.Renderer, rgb: int) {
	sdl.SetRenderDrawColor(r, u8(rgb >> 16), u8(rgb >> 8), u8(rgb), 255)
}

dialog_rect :: proc(r: ^sdl.Renderer, x, y, w, h, color: int, outline := false) {
	rect := sdl.FRect{f32(x), f32(y), f32(w), f32(h)}
	dialog_color(r, color)
	if outline {sdl.RenderRect(r, &rect)} else {sdl.RenderFillRect(r, &rect)}
}

dialog_text :: proc(r: ^sdl.Renderer, x, y: int, label: string, color := D_Text, limit := 96) {
	text := label[:min(len(label), limit)]
	dialog_color(r, color)
	sdl.RenderDebugText(r, f32(x), f32(y), fmt.ctprintf("%s", text))
}

dialog_control :: proc(r: ^sdl.Renderer, w: ^dialog.Widget, selected: bool) {
	x, y, width, height := 24 + 10 * w.x, 80 + 10 * w.y, 10 * w.w, 10 * w.h
	switch w.kind {
	case .Button:
		dialog_rect(r, x, y, width, height, 0x385C72)
	case .Edit:
		dialog_rect(r, x, y, width, height, 0x14181C)
	case .Label:
	}
	dialog_rect(r, x, y, width, height, D_Accent if selected else 0x53606A, true)
	caption := dialog.label(w)
	offset := 8
	if w.kind == .Button {offset = max(8, (width - len(caption) * 8) / 2)}
	dialog_text(r, x + offset, y + (height - 8) / 2, caption, D_Text, (width - 16) / 8)
	if selected {dialog_rect(r, x + width - 10, y + height - 10, 10, 10, D_Accent)}
}

dialog_inspector :: proc(e: ^Dialog_Editor, r: ^sdl.Renderer) {
	dialog_rect(r, 838, 0, 242, 612, 0x24292F)
	dialog_text(r, 856, 26, "Properties")
	dialog_rect(r, 856, 58, 204, 1, 0x39414A)
	dialog_text(r, 856, 80, "Control", D_Muted)
	if e.index >= 0 {
		w := &e.doc.items[e.index]
		dialog_text(r, 856, 102, dialog.Base[w.kind])
		dialog_text(r, 856, 128, fmt.tprintf("IDC   %d", w.id))
		dialog_text(r, 856, 158, fmt.tprintf("X     %-7d Y    %d", w.x, w.y))
		dialog_text(r, 856, 180, fmt.tprintf("W     %-7d H    %d", w.w, w.h))
		dialog_text(r, 856, 216, "Text", D_Muted)
		text := dialog.label(w)
		if len(text) > 24 {text = text[len(text) - 24:]}
		dialog_text(r, 856, 236, text, D_Accent if e.editing else D_Text)
		dialog_rect(r, 856, 262, 204, 32, 0x343C44)
		dialog_text(r, 868, 274, "Edit text          F2")
	} else {
		dialog_text(r, 856, 102, "No selection")
	}
	dialog_text(r, 856, 380, "Keyboard", D_Muted)
	lines := []string {
		"Tab     Next control",
		"Arrows  Move",
		"Ctrl Z  Undo",
		"Ctrl Y  Redo",
		"Ctrl S  Save",
		"Ctrl E  Export HPP",
	}
	for line, i in lines {dialog_text(r, 856, 404 + 20 * i, line)}
	dialog_text(r, 856, 568, fmt.tprintf("%d of 48 controls", e.doc.count), D_Muted)
}

dialog_draw :: proc(e: ^Dialog_Editor, r: ^sdl.Renderer) -> bool {
	dialog_color(r, 0x171B20)
	if !sdl.RenderClear(r) {return false}
	names := []string {
		"Label",
		"Button",
		"Edit box",
		"Undo",
		"Redo",
		"Delete",
		"Save",
		"Export HPP",
	}
	for name, i in names {
		x := 24 + i * 100
		dialog_rect(r, x, 14, 96, 32, 0x2B323B)
		dialog_text(r, x + (96 - len(name) * 8) / 2, 26, name)
	}
	dialog_text(r, 24, 60, os.base(e.path), D_Muted, 70)
	if e.doc != e.saved {dialog_text(r, 740, 60, "Modified", D_Accent)}
	dialog_rect(r, 24, 80, 800, 450, 0x20262C)
	for i in 0 ..= 80 {dialog_rect(r, 24 + i * 10, 80, 1, 450, 0x313941 if i % 5 == 0 else 0x272E35)}
	for i in 0 ..= 45 {dialog_rect(r, 24, 80 + i * 10, 800, 1, 0x313941 if i % 5 == 0 else 0x272E35)}
	for i in 0 ..< e.doc.count {dialog_control(r, &e.doc.items[i], e.index == i)}
	if e.doc.count ==
	   0 {dialog_text(r, 244, 300, "Add a label, button or edit box to begin.", D_Muted)}
	dialog_text(r, 24, 550, "Drag to move. Resize from the lower right corner.", D_Muted)
	dialog_text(r, 24, 574, e.status, D_Accent)
	dialog_inspector(e, r)
	return sdl.RenderPresent(r)
}
