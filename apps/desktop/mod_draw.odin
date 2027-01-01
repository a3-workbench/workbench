// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/toolchain"
import "core:fmt"
import "core:strings"
import sdl "vendor:sdl3"

mod_header :: proc(v: ^Preview, r: ^sdl.Renderer, w: int) {
	m := &v.mod
	dialog_rect(r, 0, 0, w, 36, Edge)
	brand(r, 13, 8)
	ui_text(r, 46, 9, "A3 Workbench", Ink, true)
	icon(r, 181, 10, .Globe if m.terrain else .Box, Accent)
	ui_text(r, 205, 9, "Terrain project" if m.terrain else "Mod project", Ink, true)
	desk.w = w
	dialog_rect(r, 0, 36, w, 40, Pane)
	names := [9]string {
		"Open",
		"Lint",
		"Build",
		"Release",
		"Stop",
		"Copy log",
		"Exit",
		"Play",
		"Format",
	}
	if m.format_until > sdl.GetTicks() {names[8] = "Apply"}
	icons := [9]Icon{.Folder, .Check, .Box, .Save, .Cross, .Copy, .Home, .Target, .File}
	for b, i in mod_boxes() {
		enabled := mod_enabled(m, i)
		if enabled && inside(b) {dialog_rect(r, b.x, b.y, b.w, b.h, Border)}
		fg := Ink if enabled else Dim
		icon(r, b.x + 7, b.y + 7, icons[i], fg)
		ui_text(r, b.x + 30, b.y + 6, names[i], fg)
	}
	dialog_rect(r, 0, 76, w, 120, Raised)
	ui_text(r, 18, 91, "Workspace", Soft)
	ui_text(r, 122, 91, v.path, Ink, true, w - 140)
	ui_text(r, 18, 119, "Executable", Soft)
	ui_text(r, 122, 119, m.tool if m.tool != "" else "HEMTT not found", Ink, false, w - 140)
	ui_text(r, 18, 147, "Output", Soft)
	ui_text(r, 122, 147, ".hemttout/build     releases", Ink)
	ui_text(
		r,
		18,
		172,
		"HEMTT can run project hooks. Only run commands on projects you trust.",
		Gold,
		false,
		w - 36,
	)
}

mod_log :: proc(m: ^Mod_View, r: ^sdl.Renderer, w, h: int) {
	dialog_rect(r, 0, 196, w, 34, Pane)
	ui_text(r, 18, 204, "Output", Ink, true)
	if m.action != "" {ui_text(r, 122, 204, fmt.tprintf("hemtt %s", m.action), Accent)}
	if m.job.truncated {ui_text(r, w - 192, 204, "Showing last 128 KiB", Gold)}
	if len(m.job.log) == 0 {
		if m.action ==
		   "" {ui_text(r, 18, 248, "Lint runs HEMTT check. Build compiles SQF and packs addons. Format edits SQF and config files in place.", Soft, false, w - 36)}
		return
	}
	lines := strings.split(string(m.job.log[:]), "\n", context.temp_allocator)
	rows := max(1, (h - 278) / 20)
	m.scroll = clamp(m.scroll, 0, max(0, len(lines) - rows))
	start := max(0, len(lines) - m.scroll - rows)
	for line, i in lines[start:len(lines) - m.scroll] {
		fg := Ink
		if strings.contains(line, "WARN") || strings.contains(line, "warning[") {fg = Gold}
		if strings.contains(line, "ERROR") || strings.contains(line, "error[") {fg = 0xFF927F}
		ui_text(r, 18, 240 + i * 20, line, fg, false, w - 36)
	}
	if len(lines) > rows {
		bar := max(10, rows * rows * 20 / len(lines))
		dialog_rect(r, w - 8, 240 + start * (rows * 20 - bar) / (len(lines) - rows), 4, bar, Dim)
	}
}

draw_mod :: proc(v: ^Preview, r: ^sdl.Renderer, w, h: int) -> bool {
	m := &v.mod
	was_running := m.job.running
	toolchain.poll(&m.job)
	if was_running &&
	   !m.job.running {notify(.Info if m.job.status == 0 else .Error, fmt.tprintf("HEMTT %s exited with code %d", m.action, m.job.status))}
	mod_header(v, r, w)
	mod_log(m, r, w, h)
	dialog_rect(r, 0, h - 30, w, 30, Pane)
	status := "Ready"
	color := Soft
	if m.action != "" {
		status = fmt.tprintf("HEMTT exited with code %d", m.job.status)
		color = Accent if m.job.status == 0 else Gold
	}
	if m.job.running {status = fmt.tprintf("Running hemtt %s", m.action); color = Accent}
	if m.job.message != "" {status = m.job.message; color = Gold}
	if v.status != "" {status = v.status}
	ui_text(r, 16, h - 24, status, color, false, w - 180)
	ui_text(r, w - 139, h - 24, "Ctrl+O   Open", Soft)
	return present_editor(r)
}
