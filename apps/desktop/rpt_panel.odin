// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

rpt_bar :: proc(r: ^sdl.Renderer, top: int) {
	dialog_rect(r, 0, top, desk.w, 34, Pane)
	if console.focus > 0 {
		ui_text(r, 16, top + 8, "Message context", Ink, true)
		ui_text(r, desk.w - 72, top + 8, "Back", Soft)
	} else if rpt_active() {
		ui_text(r, 16, top + 8, os.base(rpt.path), Ink, false, desk.w - 419)
		ui_text(
			r,
			desk.w - 390,
			top + 8,
			fmt.tprintf("%d error lines", rpt.errors),
			level_color(.Error) if rpt.errors > 0 else Soft,
			false,
			131,
		)
		ui_text(
			r,
			desk.w - 252,
			top + 8,
			fmt.tprintf("%d warnings", rpt.warnings),
			Gold if rpt.warnings > 0 else Soft,
			false,
			125,
		)
		ui_text(r, desk.w - 116, top + 8, "Stop report", Accent)
	} else {
		ui_text(r, 16, top + 8, "Open RPT", Accent)
		ui_text(r, 122, top + 8, "Select a message for context", Dim)
	}
	dialog_rect(r, 0, top + 33, desk.w, 1, Border)
}

rpt_click :: proc(x: int) {
	if console.focus > 0 {
		if x >= desk.w - 85 {console.focus = 0}
	} else if rpt_active() {
		if x >= desk.w - 126 {stop_rpt(); notify(.Info, "Stopped following report.")}
	} else if x < 110 {choose_rpt()}
}

console_context :: proc() -> (int, int) {
	return max(
		0,
		console.total - len(console.lines),
		console.focus - 4,
	), min(console.total, console.focus + 3)
}

copy_console :: proc(detail: bool) {
	start, end := max(0, console.total - len(console.lines)), console.total
	if detail {start, end = console_context()}
	b: strings.Builder
	defer strings.builder_destroy(&b)
	for i in start ..< end {
		line := console.lines[i % len(console.lines)]
		if detail || console.filter == 0 || console.filter == int(line.level) + 1 {
			fmt.sbprintf(
				&b,
				"%s%s  %s\n",
				"RPT  " if line.report else "",
				levels[line.level],
				line.message,
			)
		}
	}
	_ = sdl.SetClipboardText(
		strings.clone_to_cstring(strings.to_string(b), context.temp_allocator),
	)
}

draw_console_context :: proc(r: ^sdl.Renderer, top: int) {
	start, end := console_context()
	y := top + 8
	for i in start ..< end {
		line := console.lines[i % len(console.lines)]
		active := i + 1 == console.focus
		if active {dialog_rect(r, 0, y - 3, desk.w, 23, Chosen)}
		ui_text(r, 16, y, levels[line.level], level_color(line.level))
		if !active {
			ui_text(r, 104, y, line.message, Soft, false, desk.w - 120)
			y += 24
			continue
		}
		width, offset := 0, 0
		for _, index in line.message {
			end_byte := index + 1
			for end_byte < min(len(line.message), index + 4) &&
			    line.message[end_byte] & 0xc0 == 0x80 {end_byte += 1}
			w := ui_width(line.message[index:end_byte])
			if width + w > desk.w - 120 {
				ui_text(r, 104, y, line.message[offset:index], Ink)
				y += 21
				if y > desk.h - 24 {return}
				width = 0
				offset = index
			}
			width += w
		}
		ui_text(r, 104, y, line.message[offset:], Ink)
		y += 24
	}
}
