// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:thread"
import sdl "vendor:sdl3"

browser_rect :: proc() -> Region {
	w, h := min(desk.w - 36, 980), min(desk.h - 60, 680)
	return {(desk.w - w) / 2, (desk.h - h) / 2, w, h}
}

draw_browser :: proc(r: ^sdl.Renderer) {
	b := &browser
	if !b.active {return}
	if b.worker != nil && thread.is_done(b.worker) {finish_classes(); filter_browser()}
	a := browser_rect()
	x, y, w := a.x, a.y, a.w
	dialog_rect(r, x, y, w, a.h, Pane)
	dialog_rect(r, x, y, w, a.h, Border, true)
	for label, i in ([2]string{"Project files", "Class names"}) {
		left := x + 14 + i * 142
		if (i == 1) == b.classes {dialog_rect(r, left, y + 11, 140, 31, Chosen)}
		icon(r, left + 10, y + 18, .Folder if i == 0 else .Layers, Accent)
		ui_text(r, left + 37, y + 17, label, Ink, true)
	}
	icon(r, x + w - 32, y + 18, .Cross, Soft)
	if !b.classes {ui_text(r, x + w - 228, y + 17, "Parent", Accent); ui_text(r, x + w - 139, y + 17, "Browse", Accent)}
	dialog_rect(r, x + 15, y + 56, w - 30, 34, Edge)
	icon(r, x + 27, y + 65, .Search, Soft)
	ui_text(
		r,
		x + 54,
		y + 64,
		string(b.query[:b.n]) if b.n > 0 else "Filter by name, type or source",
		Ink if b.n > 0 else Soft,
		false,
		w - 85,
	)
	label := b.dir
	if b.classes {label = "Installed game classes" if b.scan.root != "" else "Select your Arma 3 installation in File first."}
	if b.classes && b.worker != nil {label = "Indexing local game archives..."}
	ui_text(r, x + 18, y + 101, label, Soft, false, w - 154)
	ui_text(r, x + w - 121, y + 101, fmt.tprintf("%d results", len(b.results)), Soft)
	visible := (a.h - 181) / 30
	if len(b.results) == 0 &&
	   b.worker == nil {ui_text(r, x + 23, y + 162, "No matching entries", Soft)}
	for row in 0 ..< min(visible, len(b.results) - b.scroll) {
		index := row + b.scroll
		item := browser_row(b.results[index])
		line := Region{x + 13, y + 130 + 30 * row, w - 26, 29}
		if index == b.selected ||
		   inside(
			   line,
		   ) {dialog_rect(r, line.x, line.y, line.w, line.h, Chosen if index == b.selected else Raised)}
		icon(
			r,
			x + 22,
			line.y + 7,
			.Layers if b.classes else .Folder if item.folder else .File,
			Accent,
		)
		ui_text(r, x + 51, line.y + 5, item.name, Ink, false, w / 2 - 45)
		ui_text(r, x + w / 2 + 12, line.y + 5, item.kind, Soft, false, w / 4 - 18)
		ui_text(r, x + w * 3 / 4, line.y + 5, item.detail, Soft, false, w / 4 - 18)
	}
	dialog_rect(r, x + 1, y + a.h - 46, w - 2, 45, Edge)
	ui_text(
		r,
		x + 18,
		y + a.h - 32,
		"Enter    Copy class name" if b.classes else "Enter    Open or copy path       Ctrl C    Copy path",
		Soft,
	)
	ui_text(r, x + w - 106, y + a.h - 32, "Esc    Close", Soft)
}

browser_event :: proc(v: ^Preview, r: ^sdl.Renderer, e: ^sdl.Event) -> bool {
	b := &browser
	if !b.active {return false}
	if !sdl.ConvertEventToRenderCoordinates(r, e) {return true}
	a := browser_rect()
	visible := (a.h - 181) / 30
	#partial switch e.type {
	case .KEY_DOWN:
		#partial switch e.key.scancode {
		case .ESCAPE:
			close_browser()
		case .BACKSPACE:
			b.n = max(0, b.n - 1); filter_browser()
		case .DOWN, .UP:
			b.selected = clamp(
				b.selected + (1 if e.key.scancode == .DOWN else -1),
				0,
				max(0, len(b.results) - 1),
			)
			b.scroll = clamp(b.scroll, max(0, b.selected - visible + 1), b.selected)
		case .RETURN:
			browser_choose(v, r, false)
		case .C:
			if e.key.mod & sdl.KMOD_CTRL != {} {browser_choose(v, r, true)}
		}
	case .TEXT_INPUT:
		for ch in string(e.text.text) {if ch >= 32 && ch < 127 && b.n < len(b.query) {b.query[b.n] = u8(ch); b.n += 1}}
		filter_browser()
	case .MOUSE_WHEEL:
		b.scroll = clamp(b.scroll - int(e.wheel.y * 3), 0, max(0, len(b.results) - visible))
		b.selected = b.scroll
	case .MOUSE_MOTION:
		desk.x, desk.y = int(e.motion.x), int(e.motion.y)
	case .MOUSE_BUTTON_DOWN:
		x, y := int(e.button.x) - a.x, int(e.button.y) - a.y
		if x < 0 || x >= a.w || y < 0 || y >= a.h {close_browser(); return true}
		if y < 47 {
			switch {
			case x > a.w - 50:
				close_browser()
			case x < 301:
				open_browser(v, x >= 156)
			case !b.classes && x >= a.w - 155:
				b.picking = true; choose_file(desk.window, false, true)
			case !b.classes && x >= a.w - 245:
				browse_directory(os.dir(b.dir))
			}
		} else if y >= 130 && y < 130 + visible * 30 {
			index := b.scroll + (y - 130) / 30
			if index <
			   len(
				   b.results,
			   ) {b.selected = index; if e.button.clicks >= 2 {browser_choose(v, r, false)}}
		}
	case .MOUSE_BUTTON_UP:
	case:
		return false
	}
	return true
}
