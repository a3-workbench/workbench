// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

MOD_LIMIT :: 32
MOD_ROWS :: 6
Mod_Folder :: struct {
	path, title, origin: string,
	enabled:             bool,
}
Mod_Selector :: struct {
	folders:            [dynamic]Mod_Folder,
	saved, notice:      string,
	picking, searching: bool,
	filter:             [64]u8,
	n, first:           int,
}
mod_selector: Mod_Selector

// Only the committed list is exposed to new scene and catalogue jobs.
// Workers must copy this borrowed string before leaving the UI thread.
selected_mods :: proc() -> string {return mod_selector.saved}

mod_selection_file :: proc() -> string {
	file := pref_file()
	if file == "" {return ""}
	return fmt.tprintf("%s/selected-mods-v1", os.dir(file))
}

valid_mod_path :: proc(path: string) -> bool {
	if !os.is_absolute_path(path) || !strings.equal_fold(os.base(path), "addons") {return false}
	for ch in path {if ch < 32 || ch == ';' {return false}}
	return true
}

valid_selection :: proc(paths: string) -> bool {
	if paths == "" {return true}
	if len(paths) > 32768 {return false}
	parts := strings.split_n(paths, ";", MOD_LIMIT + 1, context.temp_allocator)
	if len(parts) > MOD_LIMIT {return false}
	for path in parts {if !valid_mod_path(path) {return false}}
	return true
}

restore_mod_selection :: proc() {
	data, ok := input.read(mod_selection_file(), 32768)
	defer delete(data)
	if ok && valid_selection(string(data)) {
		delete(mod_selector.saved)
		mod_selector.saved = strings.clone(string(data))
	}
}

clear_mod_list :: proc() {
	clear_mod_icons()
	for row in mod_selector.folders {delete(row.path); delete(row.title)}
	delete(mod_selector.folders)
	mod_selector.folders = nil
}

destroy_mod_selection :: proc() {
	clear_mod_list()
	delete(mod_selector.saved)
	mod_selector = {}
}

// Read the literal name assignment only. Never run mod.cpp or follow
// paths from the metadata.
mod_title :: proc(text: string) -> string {
	for line in strings.split(text, "\n", context.temp_allocator) {
		i := strings.index_byte(line, '=')
		if i < 0 || !strings.equal_fold(strings.trim_space(line[:i]), "name") {continue}
		value := strings.trim_space(line[i + 1:])
		if len(value) < 3 || value[0] != '"' {continue}
		end := strings.index_byte(value[1:], '"')
		if end < 1 || end > 200 {continue}
		name := strings.trim_space(value[1:1 + end])
		for ch in name {if ch < 32 {return ""}}
		return name
	}
	return ""
}

mod_label :: proc(root: string) -> string {
	for file in ([?]string{"meta.cpp", "mod.cpp"}) {
		data, ok := input.read(fmt.tprintf("%s/%s", root, file), 64 << 10)
		defer delete(data)
		if ok {
			name := mod_title(string(data))
			if name != "" {return strings.clone(name)}
		}
	}
	return strings.clone(os.base(root))
}

mod_addons :: proc(root: string) -> string {
	if valid_mod_path(root) && os.is_dir(root) {return root}
	for suffix in ([?]string{"addons", "Addons", "ADDONS"}) {
		path := fmt.tprintf("%s/%s", root, suffix)
		if valid_mod_path(path) && os.is_dir(path) {return path}
	}
	return ""
}

add_mod_folder :: proc(path, source: string, enabled: bool) -> int {
	for &row, i in mod_selector.folders {
		if row.path == path || (ODIN_OS == .Windows && strings.equal_fold(row.path, path)) {
			if enabled {row.enabled = true}
			return i
		}
	}
	if len(mod_selector.folders) >= 2048 {return -1}
	root := os.dir(path)
	origin := source
	if strings.contains(root, "/workshop/content/107410/") ||
	   strings.contains(root, `\workshop\content\107410\`) {origin = "Workshop"}
	if !os.is_dir(path) {origin = "Unavailable"}
	append(
		&mod_selector.folders,
		Mod_Folder{strings.clone(path), mod_label(root), origin, enabled},
	)
	return len(mod_selector.folders) - 1
}

discover_mods :: proc(folder: string, local: bool) {
	entries, _ := os.read_directory_by_path(folder, 2048, context.allocator)
	defer os.file_info_slice_delete(entries, context.allocator)
	for entry in entries {
		if entry.type != .Directory || (local && !strings.has_prefix(entry.name, "@")) {continue}
		path := mod_addons(fmt.tprintf("%s/%s", folder, entry.name))
		if path != "" {add_mod_folder(path, "Local" if local else "Workshop", false)}
	}
}

mod_before :: proc(a, b: Mod_Folder) -> bool {
	if a.title == b.title {return a.path < b.path}
	return a.title < b.title
}

open_mod_selector :: proc() {
	clear_mod_list()
	m := &mod_selector
	m.first, m.n, m.notice = 0, 0, ""
	if m.saved != "" {
		for path in strings.split(m.saved, ";", context.temp_allocator) {add_mod_folder(path, "Local", true)}
	}
	existing := len(m.folders)
	game := game_folder()
	if game == "" {return}
	discover_mods(game, true)
	common := os.dir(game)
	if strings.equal_fold(os.base(common), "common") {
		discover_mods(fmt.tprintf("%s/workshop/content/107410", os.dir(common)), false)
	}
	slice.sort_by(m.folders[existing:], mod_before)
}

mod_folder_result :: proc(path: string) {
	m := &mod_selector
	m.picking = false
	if path == "" {return}
	addons := mod_addons(path)
	if addons == "" {m.notice = "Choose a mod folder containing Addons."; return}
	idx := add_mod_folder(addons, "Local", true)
	if idx < 0 {m.notice = "Too many installed folders."; return}
	m.n, m.first, m.notice = 0, max(0, idx - MOD_ROWS + 1), ""
}

mod_draft :: proc() -> (string, int) {
	paths := make([dynamic]string, context.temp_allocator)
	for entry in mod_selector.folders {if entry.enabled {append(&paths, entry.path)}}
	if len(paths) > MOD_LIMIT {return "", len(paths)}
	return strings.join(paths[:], ";", context.temp_allocator), len(paths)
}

apply_mods :: proc(v: ^Preview) {
	m := &mod_selector
	paths, count := mod_draft()
	if count > MOD_LIMIT ||
	   !valid_selection(paths) {m.notice = "Select up to 32 mods with shorter paths."; return}
	if !save_changed(mod_selection_file(), transmute([]u8)paths) {
		m.notice = "Could not save the mod selection."
		return
	}
	delete(m.saved)
	m.saved = strings.clone(paths)
	m.notice = ""
	reload_selected_mods(v)
}
