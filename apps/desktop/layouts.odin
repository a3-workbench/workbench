// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "core:fmt"
import "core:strings"
import sdl "vendor:sdl3"

// Only panel geometry and view choices travel between missions. Coordinates,
// selection, zoom, open dialogs and document state belong to the current file.
View_Profile :: struct {
	docks:                                      Dock_Layout,
	name:                                       [24]u8,
	length, left, right, mode:                  int,
	hide_left, hide_right, full, grid, minimap: bool,
}

Profiles :: [4]View_Profile
profiles: Profiles
profile_draft: struct {
	slot, n: int,
	text:    [24]u8,
	replace: bool,
}
profile_modes := [3]Command{.Map_View, .Relief, .Split}
profile_labels := [3]string{"Map", "Terrain", "Split"}

profile_default :: proc(i: int) -> View_Profile {
	titles := [4]string{"Mission", "Survey", "Terrain", "Overview"}
	modes := [4]int{0, 2, 1, 0}
	p := View_Profile {
		left       = 246,
		right      = 276,
		mode       = modes[i],
		grid       = i != 2,
		minimap    = true,
		hide_left  = i == 1,
		hide_right = i == 3,
		full       = i == 2,
	}
	p.length = copy(p.name[:], titles[i])
	return p
}

snapshot_profile :: proc(d: ^Desk, title: string) -> View_Profile {
	p := View_Profile {
		docks      = d.docks,
		left       = d.left,
		right      = d.right,
		hide_left  = d.no_left,
		hide_right = d.no_right,
		full       = d.full,
		grid       = d.grid,
		minimap    = d.prefs.minimap == 0,
	}
	for m, i in profile_modes {if m == d.mode {p.mode = i}}
	p.length = copy(p.name[:], title)
	return p
}

// A fixed, versioned 28-byte record per slot. Store width deltas from
// the minimums so no integer depends on host byte order or struct layout.
Profile_Data :: [4 * 28]u8
profile_bytes :: proc(set: Profiles) -> Profile_Data {
	data: Profile_Data
	for p, i in set {
		row := data[i * 28:][:28]
		row[0], row[1], row[2] = u8(p.left - 190), u8(p.right - 250), u8(p.mode)
		if p.docks.swapped {row[2] |= 4}
		if p.docks.detached[.Entities] {row[2] |= 8}
		if p.docks.detached[.Inspector] {row[2] |= 16}
		for enabled, j in ([5]bool{p.hide_left, p.hide_right, p.full, p.grid, p.minimap}) {
			if enabled {row[3] |= 1 << uint(j)}
		}
		name := p.name; copy(row[4:], name[:p.length])
	}
	return data
}

profile_parse :: proc(data: []u8) -> Profiles {
	set: Profiles
	for &p, i in set {
		p = profile_default(i)
		if len(data) != len(Profile_Data{}) {continue}
		row := data[i * 28:][:28]
		if row[0] > 210 ||
		   row[1] > 190 ||
		   row[2] >= 32 ||
		   row[2] & 3 > 2 ||
		   row[3] >= 32 {continue}
		name := strings.trim_right(string(row[4:]), "\x00")
		if strings.trim_space(name) == "" {continue}
		ok := true
		for c in name {if c < 32 || c > 126 {ok = false}}
		if !ok {continue}
		p = {
			left = int(row[0]) + 190,
			right = int(row[1]) + 250,
			mode = int(row[2] & 3),
			docks = {
				swapped = row[2] & 4 != 0,
				detached = {.Entities = row[2] & 8 != 0, .Inspector = row[2] & 16 != 0},
			},
			hide_left = row[3] & 1 != 0,
			hide_right = row[3] & 2 != 0,
			full = row[3] & 4 != 0,
			grid = row[3] & 8 != 0,
			minimap = row[3] & 16 != 0,
		}
		p.length = copy(p.name[:], name)
	}
	return set
}

profile_path :: proc() -> string {
	path := pref_file()
	return fmt.tprintf("%s-layouts-v1", path) if path != "" else ""
}

load_profiles :: proc() {
	data, _ := input.read(profile_path(), len(Profile_Data{}))
	defer delete(data)
	profiles = profile_parse(data)
}

profile_write :: proc(i: int, p: View_Profile) -> bool {
	next := profiles
	next[i] = p
	bytes := profile_bytes(next)
	if !save_changed(
		profile_path(),
		bytes[:],
	) {notify(.Error, "Could not save layouts."); return false}
	profiles = next
	return true
}

profile_stop :: proc() {
	if profile_draft.slot != 0 {end_typing(desk.window)}
	profile_draft = {}
}

profile_action :: proc(v: ^Preview, cmd: Command, i: int) {
	if i < 0 || i >= len(profiles) {return}
	p := profiles[i]
	#partial switch cmd {
	case .Layout_Save:
		profile_draft = {
			slot    = i + 1,
			n       = p.length,
			text    = p.name,
			replace = true,
		}
		begin_typing(desk.window)
	case .Layout_Reset:
		_ = profile_write(i, profile_default(i))
	case .Layout_Load:
		desk.docks = p.docks
		desk.no_left, desk.no_right, desk.full = p.hide_left, p.hide_right, p.full
		desk.left, desk.right, desk.grid = p.left, p.right, p.grid
		desk.prefs.minimap = 0 if p.minimap else 1
		mode := profile_modes[p.mode]
		if mode != .Map_View && !has_elevation(v) {
			mode = .Map_View
			notify(.Warning, "Terrain unavailable. Layout opened in map view.")
		}
		view_command(v, mode)
	}
}

profile_key :: proc(e: ^sdl.Event) {
	d := &profile_draft
	if e.type == .TEXT_INPUT {
		for c in string(e.text.text) {
			if c < 32 || c > 126 {continue}
			if d.replace {d.n = 0; d.replace = false}
			if d.n < len(d.text) {d.text[d.n] = u8(c); d.n += 1}
		}
		return
	}
	#partial switch e.key.scancode {
	case .BACKSPACE:
		d.n = 0 if d.replace else max(0, d.n - 1)
		d.replace = false
	case .ESCAPE:
		profile_stop()
	case .RETURN, .KP_ENTER:
		title := strings.trim_space(string(d.text[:d.n]))
		if title == "" {notify(.Warning, "Enter a layout name."); return}
		if profile_write(d.slot - 1, snapshot_profile(&desk, title)) {profile_stop()}
	}
}
