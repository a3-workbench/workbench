// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "core:fmt"
import "core:os"
import "core:strings"
import sdl "vendor:sdl3"

setup_issue: string

game_folder :: proc() -> string {
	if scenery.root == "" {return ""}
	return os.dir(strings.trim_right(scenery.root, "/\\"))
}

setup_path :: proc() -> string {
	path := pref_file()
	if path == "" {return ""}
	return fmt.tprintf("%s/game-folder", os.dir(path))
}

configured_addons :: proc() -> string {
	data, ok := input.read(setup_path(), 128 * 1024)
	if !ok && os.is_file(setup_path()) {desk.welcome = false}
	if !ok {return ""}
	defer delete(data)
	desk.welcome = false
	return strings.clone(string(data), context.temp_allocator)
}

save_setup :: proc() {
	path := setup_path()
	if !save_changed(path, transmute([]u8)scenery.root) {
		fmt.eprintln("Cannot store the game directory.")
	}
}

set_game_folder :: proc(r: ^sdl.Renderer, path: string) {
	dir := fmt.tprintf("%s/Addons", path)
	if !os.is_file(fmt.tprintf("%s/map_altis.pbo", dir)) {dir = path}
	if !os.is_file(fmt.tprintf("%s/map_altis.pbo", dir)) {
		setup_issue = "Choose the Arma 3 folder containing Addons/map_altis.pbo."
		return
	}
	load_world(r, dir)
	if scenery.root != dir {setup_issue = "Could not load Altis from that folder."; return}
	setup_issue = ""
	desk.satellite = true
	save_setup()
}

setup_panel :: proc(r: ^sdl.Renderer) {
	desk.count = 0
	w, h := min(550, desk.w - 24), 394
	x, y := (desk.w - w) / 2, (desk.h - h) / 2
	dialog_rect(r, x, y, w, h, Pane)
	dialog_rect(r, x, y, w, h, Border, true)
	brand(r, x + 24, y + 21)
	ui_text(r, x + 62, y + 22, "Set up Workbench", Ink, true)
	button(r, {x + w - 52, y + 15, 32, 30}, .Cross, "", .Close)
	dialog_rect(r, x, y + 60, w, 1, Border)
	ui_text(r, x + 24, y + 81, "Arma 3 installation", Ink, true)
	ui_text(
		r,
		x + 24,
		y + 108,
		"Load terrain, models and previews from your local game files.",
		Soft,
		false,
		w - 45,
	)
	path := game_folder()
	field := Region{x + 24, y + 142, w - 160, 35}
	dialog_rect(r, field.x, field.y, field.w, field.h, Edge)
	icon(r, x + 34, y + 152, .Check if path != "" else .Folder, Accent)
	ui_text(
		r,
		x + 60,
		y + 150,
		path if path != "" else "No installation selected",
		Ink,
		false,
		field.w - 44,
	)
	button(r, {x + w - 126, y + 142, 102, 35}, .Folder, "Browse", .Game_Folder)
	if setup_issue != "" {
		ui_text(r, x + 24, y + 189, setup_issue, Gold, false, w - 48)
	} else {
		ui_text(r, x + 24, y + 189, "You can change this later from the File menu.", Soft)
	}
	dialog_rect(r, x + 24, y + 225, w - 48, 1, Border)
	for label, i in ([3]string{"Search commands", "Place objects", "Edit an entity"}) {
		left := x + 24 + i * ((w - 48) / 3)
		ui_text(r, left, y + 244, label, Soft)
		key := [3]string{shortcut(.Palette), shortcut(.Props), shortcut(.Attributes)}
		keycap(r, left + ui_width(key[i]) + 14, y + 272, key[i])
	}
	dialog_rect(r, x, y + h - 72, w, 1, Border)
	button(r, {x + 20, y + h - 54, 126, 35}, .Folder, "Open file", .Open)
	button(r, {x + 157, y + h - 54, 143, 35}, .Plus, "New project", .New_Project)
	button(r, {x + w - 161, y + h - 54, 138, 35}, .Map, "Explore map", .Close, true)
}

// Preferences are small and only committed on explicit setup or a clean
// shutdown. Preserve file timestamps when an editor session changes nothing.
save_changed :: proc(path: string, bytes: []u8) -> bool {
	if path == "" {return false}
	if len(bytes) == 0 && os.is_file(path) {
		file, err := os.open(path)
		if err != nil {return false}
		defer os.close(file)
		size, problem := os.file_size(file)
		if problem == nil && size == 0 {return true}
	}
	data, ok := input.read(path, 128 * 1024)
	defer delete(data)
	if ok && string(bytes) == string(data) {return true}
	return os.write_entire_file(path, bytes) == nil
}
