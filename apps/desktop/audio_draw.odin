// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

Audio_Button :: struct {
	x, width: int,
	label:    string,
	icon:     Icon,
}
Audio_Buttons :: [?]Audio_Button {
	{8, 78, "Open", .Folder},
	{88, 116, "Normalize", .Check},
	{206, 88, "Mono", .Check},
	{298, 30, "", .Minus},
	{391, 30, "", .Plus},
	{429, 85, "Reset", .Undo},
	{516, 118, "Save WAV", .Save},
}

audio_waveform :: proc(r: ^sdl.Renderer, a: ^Audio_View, w, h, stop: int) {
	width := w - 80
	left := 40 + width * a.edit.start_ms / a.duration
	right := 40 + width * stop / a.duration
	channels := a.clip.channels
	bins := len(a.peaks) / channels
	row := (h - 236) / channels
	ticks := max(1, width / 110)
	for i in 0 ..= ticks {
		x := 40 + width * i / ticks
		ui_text(
			r,
			x - 14,
			113,
			fmt.tprintf("%.2fs", f64(a.duration * i) / (1000 * f64(ticks))),
			Soft,
			false,
			min(96, w - x + 14),
		)
	}
	for c in 0 ..< channels {
		y := 138 + c * row
		center := y + row / 2
		dialog_rect(r, 40, y, width, row - 2, Edge)
		dialog_rect(r, left, y, max(1, right - left), row - 2, Chosen)
		for i in 1 ..< ticks {dialog_rect(r, 40 + width * i / ticks, y, 1, row - 2, Border)}
		ui_text(r, 14, center - 9, "M" if channels == 1 else ("L" if c == 0 else "R"), Soft, true)
		for x in 0 ..< width {
			lo, hi := 0, 0
			for i in x * bins / width ..< ((x + 1) * bins + width - 1) / width {
				p := a.peaks[i * channels + c]
				lo, hi = min(lo, p.x), max(hi, p.y)
			}
			top := center - hi * (row / 2 - 8) / 32768
			bottom := center - lo * (row / 2 - 8) / 32768
			selected := x + 40 >= left && x + 40 < right
			dialog_rect(r, 40 + x, top, 1, bottom - top + 1, Accent if selected else Dim)
		}
	}
	for x in ([2]int{left, right}) {
		dialog_rect(r, x - 1, 138, 2, h - 236, Accent)
		dialog_rect(r, x - 4, 138, 8, 8, Accent)
		dialog_rect(r, x - 4, h - 106, 8, 8, Accent)
	}
}

draw_audio :: proc(v: ^Preview, r: ^sdl.Renderer, w, h: int) -> bool {
	a := &v.sound
	dialog_rect(r, 0, 0, w, 36, Edge)
	brand(r, 13, 8)
	ui_text(r, 43, 9, "Workbench", Ink, true)
	ui_text(r, 182, 9, "Audio editor", Soft)
	ui_text(r, 310, 9, os.base(v.path), Ink, false, max(0, w - 326))
	dialog_rect(r, 0, 36, w, 40, Pane)
	for btn, i in Audio_Buttons {
		on := i == 1 && a.edit.normalize || i == 2 && a.edit.mono
		if on {dialog_rect(r, btn.x, 41, btn.width, 30, Chosen)}
		icon(r, btn.x + 7, 48, btn.icon, Accent if on || i == 6 else Soft)
		ui_text(r, btn.x + 29, 47, btn.label, Accent if on else Ink)
	}
	ui_text(r, 331, 47, fmt.tprintf("%d dB", a.edit.gain_db), Ink)
	stop := a.edit.end_ms if a.edit.end_ms > 0 else a.duration
	if w > 100 && h > 260 {
		meta := fmt.tprintf(
			"Source     PCM 16-bit      %d Hz      %s      %.3f s",
			a.clip.rate,
			"Stereo" if a.clip.channels == 2 else "Mono",
			f64(a.duration) / 1000,
		)
		ui_text(r, 40, 85, meta, Ink)
		audio_waveform(r, a, w, h, stop)
		ui_text(r, 40, h - 76, "Selection", Soft, true)
		ui_text(
			r,
			145,
			h - 76,
			fmt.tprintf(
				"In   %d ms      Out   %d ms      Length   %d ms",
				a.edit.start_ms,
				stop,
				stop - a.edit.start_ms,
			),
			Ink,
		)
	}
	dialog_rect(r, 0, h - 28, w, 28, Pane)
	hint := "Drag to trim      Ctrl+A   Select all      Up / Down   Gain      Ctrl+S   Save copy"
	if v.status != "" {hint = v.status}
	ui_text(r, 16, h - 23, hint, Soft, false, max(0, w - 32))
	return sdl.RenderPresent(r)
}
