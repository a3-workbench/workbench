// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

Preferences :: struct {
	theme, tint, grid, marker, filter, detail, minimap, driver: int,
}

colors := [5][10]int {
	{Ink, Soft, Dim, Pane, Raised, Edge, Border, Accent, Chosen, Gold},
	{
		0xF2EDE5,
		0xC1B7AC,
		0xA99B90,
		0x292725,
		0x36312E,
		0x1B1918,
		0x514943,
		0xFFBE78,
		0x59412D,
		0x96E0ED,
	},
	{
		0xEBF3FF,
		0xAEC0D8,
		0x8DA2BD,
		0x192536,
		0x253248,
		0x0D1622,
		0x394E68,
		0x80C5FF,
		0x204367,
		0xFFD180,
	},
	{
		0xFFFFFF,
		0xE3E3E3,
		0xAEAEAE,
		0x101010,
		0x232323,
		0x000000,
		0x727272,
		0xFFF67C,
		0x434126,
		0x71E9FF,
	},
	{
		0xFEF5FF,
		0xC6BBD2,
		0xA79BB3,
		0x29232F,
		0x37303E,
		0x19171D,
		0x53495E,
		0xCDABFF,
		0x4E396A,
		0xFFCB88,
	},
}

theme_color :: proc(color: int) -> int {
	if desk.prefs.tint != 0 && (color == Accent || color == Chosen) {
		return colors[desk.prefs.tint - 1][7 if color == Accent else 8]
	}
	for token, i in colors[0] {
		if token == color {return colors[desk.prefs.theme][i]}
	}
	return color
}

cycle_theme :: proc() {desk.prefs.theme = (desk.prefs.theme + 1) % len(colors)}

options := [?]string {
	"Theme",
	"Accent",
	"Interface scale",
	"Terrain detail",
	"Map filtering",
	"Grid opacity",
	"Marker size",
	"Minimap",
	"Renderer (restart)",
}
values := [len(options)][]string {
	{"Graphite", "Umber", "Midnight", "High contrast", "Plum"},
	{"Theme default", "Steel", "Amber", "Sky", "Lemon", "Lilac"},
	{"100%", "125%", "150%", "175%", "200%"},
	{"Balanced", "Fine", "Fast"},
	{"Linear", "Nearest"},
	{"Medium", "Strong", "Subtle"},
	{"Medium", "Large", "Small"},
	{"Visible", "Hidden"},
	{"Auto", "Vulkan", "OpenGL", "Software"},
}
option_refs :: proc() -> [len(options)]^int {
	p := &desk.prefs
	return {
		&p.theme,
		&p.tint,
		&desk.scale,
		&p.detail,
		&p.filter,
		&p.grid,
		&p.marker,
		&p.minimap,
		&p.driver,
	}
}
cycle_option :: proc(arg: int) {
	i := abs(arg) - 1
	if i < 0 || i >= len(options) {return}
	refs := option_refs()
	n := len(values[i])
	refs[i]^ = (refs[i]^ + n + (1 if arg > 0 else -1)) % n
}

pref_file :: proc() -> string {
	dir := sdl.GetPrefPath("a3-workbench", "workbench")
	if dir == nil {return ""}
	defer sdl.free(dir)
	return fmt.tprintf("%sdisplay-v1", string(cstring(dir)))
}

restore_preferences :: proc() {
	data, ok := input.read(pref_file(), len(options))
	if !ok {return}
	defer delete(data)
	if len(data) != len(options) {return}
	for p, i in option_refs() {
		if int(data[i]) < len(values[i]) {p^ = int(data[i])}
	}
}

store_preferences :: proc() {
	data: [len(options)]u8
	for p, i in option_refs() {data[i] = u8(p^)}
	if os.write_entire_file(pref_file(), data[:]) !=
	   nil {fmt.eprintln("Unable to save display preferences")}
}

preferences_panel :: proc(r: ^sdl.Renderer) {
	desk.count = 0
	x, y := (desk.w - 480) / 2, (desk.h - 514) / 2
	dialog_rect(r, x + 4, y + 6, 480, 514, Edge)
	dialog_rect(r, x, y, 480, 514, Pane)
	dialog_rect(r, x, y, 480, 514, Border, true)
	icon(r, x + 19, y + 17, .Settings, Accent)
	ui_text(r, x + 47, y + 16, "Preferences", Ink, true)
	ui_text(
		r,
		x + 265,
		y + 16,
		fmt.tprintf("Active   %s", string(sdl.GetRendererName(r))),
		Soft,
		false,
		168,
	)
	button(r, {x + 438, y + 10, 32, 30}, .Cross, "", .Close)
	dialog_rect(r, x, y + 48, 480, 1, Border)
	refs := option_refs()
	for name, i in options {
		top := y + 85 + i * 38 + (32 if i >= 3 else 0)
		if i == 0 ||
		   i ==
			   3 {ui_text(r, x + 21, top - 27, "Appearance" if i == 0 else "Graphics", Accent, true)}
		ui_text(r, x + 21, top + 6, name, Ink)
		dialog_rect(r, x + 225, top, 235, 30, Edge)
		button(r, {x + 225, top, 32, 30}, .Minus, "", .Option, false, true, -(i + 1))
		button(r, {x + 428, top, 32, 30}, .Plus, "", .Option, false, true, i + 1)
		label := values[i][refs[i]^]
		ui_text(r, x + 342 - ui_width(label) / 2, top + 6, label, Ink)
	}
	dialog_rect(r, x, y + 459, 480, 1, Border)
	button(r, {x + 13, y + 470, 158, 32}, .Rotate, "Restore defaults", .Reset_Options)
	button(r, {x + 369, y + 470, 91, 32}, .Check, "Done", .Close, true)
}
