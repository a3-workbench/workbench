// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "core:fmt"
import sdl "vendor:sdl3"

Preferences :: struct {
	theme, tint, grid, marker, filter, detail, minimap, driver, objects: int,
	texture, shadows, haze, sampling, aa:                                int,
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
		0x552943,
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
	"Scene quality",
	"Map filtering",
	"Grid opacity",
	"Marker size",
	"Minimap",
	"Renderer (restart)",
	"Object distance",
	"Model textures",
	"Sun shadows",
	"Distance haze",
	"Texture filter",
	"Anti-aliasing",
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
	{"950 m", "1.7 km", "Off", "350 m", "2.5 km", "4 km", "6 km"},
	{"256 px", "512 px", "128 px"},
	{"Soft", "Fine", "Off"},
	{"Light", "Dense", "Off"},
	{"Linear", "Nearest"},
	{"Adaptive", "Strong", "Off"},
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
		&p.objects,
		&p.texture,
		&p.shadows,
		&p.haze,
		&p.sampling,
		&p.aa,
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
	// Versions before texture controls stored nine or ten bytes.
	if len(data) < 9 {return}
	for p, i in option_refs() {
		if i < len(data) && int(data[i]) < len(values[i]) {p^ = int(data[i])}
	}
}

store_preferences :: proc() {
	data: [len(options)]u8
	for p, i in option_refs() {data[i] = u8(p^)}
	if !save_changed(pref_file(), data[:]) {
		fmt.eprintln("Unable to save display preferences")}
}

preference_page: int

choose_option :: proc(arg: int) {
	i := arg / 10
	refs := option_refs()
	refs[i]^ = arg % 10
}

preference_row :: proc(r: ^sdl.Renderer, i, x, y, w: int) {
	refs := option_refs()
	ui_text(r, x, y + 8, options[i], Ink)
	items := values[i]
	width := (w - 148) / len(items)
	start := x + w - width * len(items)
	dialog_rect(r, start, y, width * len(items), 33, Edge)
	// Keep saved setting indices stable while presenting increasing detail.
	order := [5]int{0, 1, 2, 3, 4}
	switch i {
	case 3, 10, 11, 12, 14:
		order = {2, 0, 1, 3, 4}
	case 9:
		order = {2, 3, 0, 1, 4}
	}
	for j, slot in order[:len(items)] {
		label := items[j]
		b := Region{start + width * slot + 2, y + 2, width - 3, 29}
		active := refs[i]^ == j
		hover := register(b, .Choose_Option, i * 10 + j)
		if active || hover {dialog_rect(r, b.x, b.y, b.w, b.h, Chosen if active else Raised)}
		ui_text(r, b.x + (b.w - ui_width(label)) / 2, b.y + 5, label, Accent if active else Soft)
	}
}

choose_theme :: proc(r: ^sdl.Renderer, x, y, w: int) {
	width := (w - 4) / 2
	for label, i in values[0] {
		b := Region{x + (i % 2) * (width + 4), y + (i / 2) * 48, width, 44}
		selected := desk.prefs.theme == i
		hover := register(b, .Choose_Option, i)
		dialog_rect(r, b.x, b.y, b.w, b.h, Raised if hover else Pane)
		dialog_rect(r, b.x, b.y, b.w, b.h, Accent if selected else Border, true)
		for token, k in ([3]int{5, 4, 7}) {
			dialog_rect(r, b.x + 12 + k * 11, b.y + 12, 11, 20, colors[i][token])
		}
		ui_text(r, b.x + 57, b.y + 13, label, Ink, selected)
		if selected {icon(r, b.x + b.w - 28, b.y + 13, .Check, Accent)}
	}
	ui_text(r, x, y + 171, "Accent", Ink)
	for label, j in values[1] {
		left := x + 104 + 68 * j
		b := Region{left, y + 161, 66, 38}
		active := desk.prefs.tint == j
		hover := register(b, .Choose_Option, 10 + j)
		if hover || active {dialog_rect(r, b.x, b.y, b.w, b.h, Raised)}
		if active {dialog_rect(r, b.x, b.y, b.w, b.h, Accent, true)}
		if j == 0 {ui_text(r, left + 8, b.y + 10, "Theme", Soft)} else {
			dialog_rect(r, left + 16, b.y + 14, 34, 10, colors[j - 1][7])
		}
		if hover {ui_text(r, x, y + 193, label, Soft)}
	}
	preference_row(r, 2, x, y + 226, w)
	ui_text(r, x, y + 274, "Scale adjusts to fit smaller windows.", Soft)
}

preferences_panel :: proc(r: ^sdl.Renderer) {
	desk.count = 0
	w := min(648, desk.w - 32)
	x, y := (desk.w - w) / 2, (desk.h - 486) / 2
	dialog_rect(r, x, y, w, 486, Pane)
	dialog_rect(r, x, y, w, 486, Border, true)
	icon(r, x + 22, y + 17, .Settings, Accent)
	ui_text(r, x + 50, y + 16, "Preferences", Ink, true)
	button(r, {x + w - 46, y + 10, 32, 30}, .Cross, "", .Close)
	dialog_rect(r, x + 1, y + 48, w - 2, 45, Edge)
	tab_icons := [6]Icon{.Sun, .Layers, .Map, .Layout, .Command, .Box}
	tabs := [6]string{"Appearance", "Graphics", "Map", "Layouts", "Keys", "Mods"}
	offset := x + 12; widths := [6]int{127, 108, 74, 98, 76, 81}
	for title, i in tabs {
		width := widths[i]
		button(
			r,
			{offset, y + 54, width, 33},
			tab_icons[i],
			title,
			.Settings_Tab,
			preference_page == i,
			true,
			i,
		)
		offset += width + 4
	}
	switch preference_page {
	case MOD_PAGE:
		mod_selector_panel(r, x + 24, y + 103, w - 48)
	case 4:
		bindings_panel(r, x + 24, y + 103, w - 48)
	case 3:
		layout_panel(r, x + 24, y + 103, w - 48)
	case 0:
		choose_theme(r, x + 24, y + 114, w - 48)
	case 1:
		for index, row in ([8]int{8, 3, 9, 10, 13, 14, 11, 12}) {
			preference_row(r, index, x + 24, y + 99 + 37 * row, w - 48)
		}
		ui_text(r, x + 24, y + 398, fmt.tprintf("Scene renderer    %s", gpu_description(r)), Soft)
	case 2:
		for index, row in ([4]int{4, 5, 6, 7}) {
			preference_row(r, index, x + 24, y + 110 + 45 * row, w - 48)
		}
	}
	dialog_rect(r, x, y + 428, w, 1, Border)
	if preference_page == MOD_PAGE {mod_footer(r, x, y + 441, w); return}
	b := Region{x + 16, y + 441, 138, 32}
	if register(b, .Reset_Options) {dialog_rect(r, b.x, b.y, b.w, b.h, Raised)}
	ui_text(r, b.x + 8, b.y + 7, "Restore defaults", Ink)
	button(r, {x + w - 113, y + 441, 94, 32}, .Check, "Done", .Close, true)
}

preference_action :: proc(v: ^Preview, cmd: Command, arg: int) {
	#partial switch cmd {
	case .Layouts, .Layout_Save, .Layout_Reset:
		view_command(v, cmd, arg)
	case .Choose_Option:
		choose_option(arg)
	case .Bindings, .Key_Edit, .Key_Reset, .Key_Scroll, .Key_Search:
		binding_action(cmd, arg)
	case .Mod_List:
		mod_action(v, arg)
	case .Settings_Tab:
		preference_page = arg
		if arg == MOD_PAGE {open_mod_selector()}
	case .Preferences_View:
		if preference_page == MOD_PAGE {open_mod_selector()}
	case .Option:
		cycle_option(arg)
	case .Reset_Options:
		if preference_page == MOD_PAGE {
			mod_selector.notice = ""
			for &row in mod_selector.folders {row.enabled = false}
			return
		}
		if preference_page == 4 {binding_action(cmd, 0); return}
		desk.prefs = {}
		desk.scale = 0
		desk.left = 246
		desk.right = 276
	}
}
