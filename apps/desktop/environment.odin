// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "core:fmt"
import "core:math"
import sdl "vendor:sdl3"

Environment :: struct {
	initial, saved, current: mission.Intel,
	available:               bool,
}

environment_open: bool
staged_intel: mission.Intel
conditions := [?]string {
	"Year",
	"Month",
	"Day",
	"Hour",
	"Minute",
	"Overcast",
	"Rain",
	"Fog",
	"Wind",
}

environment_command :: proc(v: ^Preview, cmd: Command, arg: int) {
	env := &v.scene.env
	switch {
	case cmd == .Environment_View:
		if !env.available {v.status = "Open a mission with readable Intel settings."; return}
		environment_open = true
		staged_intel = env.current
	case cmd == .Weather_Apply:
		env.current = staged_intel
		environment_open = false
	case cmd == .Weather_Adjust:
		adjust_intel(&staged_intel, arg)
	case cmd == .Time_Preset:
		staged_intel.hour = arg
		staged_intel.minute = 0
	}
}

adjust_intel :: proc(s: ^mission.Intel, arg: int) {
	i := abs(arg) - 1
	d := 1 if arg > 0 else -1
	if i >= 5 {
		values := [4]^f64{&s.overcast, &s.rain, &s.fog, &s.wind}
		target := values[i - 5]
		target^ = clamp(math.round(target^ * 100 + f64(5 * d)) / 100, 0, 1)
		return
	}
	fields := [5]^int{&s.year, &s.month, &s.day, &s.hour, &s.minute}
	lo := [5]int{1, 1, 1, 0, 0}
	hi := [5]int{9999, 12, 31, 23, 59}
	v := fields[i]
	v^ += d
	if v^ < lo[i] {v^ = hi[i]}
	if v^ > hi[i] {v^ = lo[i]}
	if !mission.intel_valid(s^) {
		s.day = 1 if i == 2 && d > 0 else 28
		if i != 2 || d < 0 {
			for s.day < 31 {s.day += 1; if !mission.intel_valid(s^) {s.day -= 1; break}}
		}
	}
}

environment_panel :: proc(r: ^sdl.Renderer) {
	desk.count = 0
	x, y := (desk.w - 504) / 2, (desk.h - 422) / 2
	dialog_rect(r, x, y, 504, 422, Pane)
	dialog_rect(r, x, y, 504, 422, Border, true)
	icon(r, x + 18, y + 16, .Sun, Accent)
	ui_text(r, x + 46, y + 15, "Mission environment", Ink, true)
	button(r, {x + 459, y + 9, 32, 30}, .Cross, "", .Close)
	dialog_rect(r, x, y + 47, 504, 1, Border)
	s := staged_intel
	for hour, i in ([4]int{6, 12, 18, 0}) {
		labels := [4]string{"Dawn", "Noon", "Dusk", "Midnight"}
		button(
			r,
			{x + 16 + 118 * i, y + 61, 116, 30},
			.Sun,
			labels[i],
			.Time_Preset,
			s.hour == hour && s.minute == 0,
			true,
			hour,
		)
	}
	ui_text(r, x + 20, y + 116, "Date and time", Accent, true)
	ui_text(r, x + 264, y + 116, "Weather", Accent, true)
	numbers := [5]int{s.year, s.month, s.day, s.hour, s.minute}
	weather := [4]f64{s.overcast, s.rain, s.fog, s.wind}
	for name, i in conditions {
		left := x + 20 + (244 if i >= 5 else 0)
		top := y + 146 + (i % 5) * 40
		ui_text(r, left, top + 6, name, Soft)
		label :=
			fmt.tprintf("%02d", numbers[i]) if i < 5 else fmt.tprintf("%.0f%%", weather[i - 5] * 100)
		dialog_rect(r, left + 85, top, 132, 31, Edge)
		ui_text(r, left + 151 - ui_width(label) / 2, top + 6, label, Ink)
		button(r, {left + 85, top, 32, 31}, .Minus, "", .Weather_Adjust, false, true, -i - 1)
		button(r, {left + 185, top, 32, 31}, .Plus, "", .Weather_Adjust, false, true, i + 1)
	}
	dialog_rect(r, x, y + 360, 504, 1, Border)
	ui_text(r, x + 18, y + 382, "Saved with the next mission copy", Soft)
	button(r, {x + 391, y + 374, 96, 34}, .Check, "Apply", .Weather_Apply, true)
}

preview_light :: proc(r: ^sdl.Renderer, m: ^Mission_Map, a: Region) {
	if !m.env.available {return}
	s := m.env.current
	hour := f64(s.hour) + f64(s.minute) / 60
	sun := clamp(0.5 + math.sin((hour - 6) * math.PI / 12) * 1.6, 0, 1)
	rect := sdl.FRect{f32(a.x), f32(a.y), f32(a.w), f32(a.h)}
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_BLEND)
	sdl.SetRenderDrawColor(r, 8, 16, 35, u8((1 - sun) * 195 + 36 * s.overcast))
	sdl.RenderFillRect(r, &rect)
	sdl.SetRenderDrawColor(r, 168, 179, 188, u8((0.24 + 0.7 * sun) * (174 * s.fog + 48 * s.rain)))
	sdl.RenderFillRect(r, &rect)
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_NONE)
}
