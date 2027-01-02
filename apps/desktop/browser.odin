// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "base:runtime"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"
import "core:thread"
import sdl "vendor:sdl3"

Class_Scan :: struct {
	mods:    string,
	root:    string,
	storage: runtime.Allocator,
	list:    library.Class_List,
}
Asset_Row :: struct {
	name, kind, detail: string,
	folder:             bool,
}
Browser :: struct {
	active, classes, picking: bool,
	dir:                      string,
	files:                    [dynamic]Asset_Row,
	results:                  [dynamic]int,
	query:                    [120]u8,
	n, scroll, selected:      int,
	scan:                     Class_Scan,
	worker:                   ^thread.Thread,
}
browser: Browser

scan_classes :: proc(s: ^Class_Scan) {
	context.allocator = s.storage
	s.list = library.browse(s.root, s.mods)
}

finish_classes :: proc() {
	if browser.worker == nil {return}
	thread.join(browser.worker)
	thread.destroy(browser.worker)
	browser.worker = nil
}
free_files :: proc() {
	for f in browser.files {delete(f.name)}
	clear(&browser.files)
}
destroy_browser :: proc() {
	finish_classes()
	library.destroy_list(&browser.scan.list)
	delete(browser.scan.mods)
	delete(browser.scan.root)
	free_files()
	delete(browser.dir)
	delete(browser.files)
	delete(browser.results)
	browser = {}
}

row_less :: proc(a, b: Asset_Row) -> bool {
	if a.folder != b.folder {return a.folder}
	return a.name < b.name
}

asset_category :: proc(name: string) -> string {
	ext := os.ext(name)
	for suffix in ([]string{".obj", ".p3d", ".fbx"}) {if strings.equal_fold(ext, suffix) {return "Model"}}
	if strings.equal_fold(ext, ".a3graph") {return "SQF graph"}
	if strings.equal_fold(ext, ".rpt") {return "Report"}
	if strings.equal_fold(ext, ".sqm") {return "Mission"}
	if strings.equal_fold(ext, ".paa") || strings.equal_fold(ext, ".png") {return "Texture"}
	if strings.equal_fold(ext, ".wav") {return "Audio"}
	if strings.equal_fold(ext, ".a3dialog") {return "Dialog"}
	if strings.equal_fold(name, "project.toml") {return "Project"}
	return "File"
}

browse_directory :: proc(dir: string) {
	b := &browser
	files, err := os.read_directory_by_path(dir, 8192, context.allocator)
	defer os.file_info_slice_delete(files, context.allocator)
	if err != nil && err != .EOF {notify(.Error, "Cannot read folder."); return}
	next := strings.clone(dir)
	delete(b.dir)
	b.dir = next
	free_files()
	for f in files {
		if f.name == ".git" || f.name == "." || f.name == ".." {continue}
		if f.type != .Directory && f.type != .Regular {continue}
		name := strings.clone(f.name)
		folder := f.type == .Directory
		append(
			&b.files,
			Asset_Row {
				name,
				"Folder" if folder else asset_category(name),
				"" if folder else os.ext(name),
				folder,
			},
		)
	}
	slice.sort_by(b.files[:], row_less)
	b.n = 0
	filter_browser()
}

browser_row :: proc(i: int) -> Asset_Row {
	if !browser.classes {return browser.files[i]}
	item := browser.scan.list.items[i]
	return {item.name, item.group, item.archive, false}
}

filter_browser :: proc() {
	b := &browser
	b.scroll, b.selected = 0, 0
	clear(&b.results)
	if b.classes && b.worker != nil {return}
	query := string(b.query[:b.n])
	words := strings.fields(query, context.temp_allocator)
	for i in 0 ..< (len(b.scan.list.items) if b.classes else len(b.files)) {
		item := browser_row(i)
		match := true
		for word in words {
			if !matches(item.name, word) &&
			   !matches(item.kind, word) &&
			   !matches(item.detail, word) {match = false; break}
		}
		if match {append(&b.results, i)}
	}
}

close_browser :: proc() {
	browser.active = false
	end_typing(desk.window)
}

open_browser :: proc(v: ^Preview, classes: bool) {
	b := &browser
	b.active, b.classes, b.n = true, classes, 0
	desk.welcome = false
	stop_input()
	begin_typing(desk.window)
	if classes {
		if scenery.root != "" && b.scan.root != scenery.root {
			finish_classes()
			library.destroy_list(&b.scan.list)
			delete(b.scan.mods)
			delete(b.scan.root)
			b.scan = {
				root    = strings.clone(scenery.root),
				mods    = strings.clone(editor_mods()),
				storage = context.allocator,
			}
			b.worker = thread.create_and_start_with_poly_data(&b.scan, scan_classes)
		}
		filter_browser()
	} else {
		// A failed directory change must never leave class indices in the file tab.
		filter_browser()
		dir := b.dir
		if dir == "" && v.path != "" {dir = v.path if os.is_dir(v.path) else os.dir(v.path)}
		if dir == "" {dir = "."}
		full, err := os.get_absolute_path(dir, context.temp_allocator)
		if err == nil {browse_directory(full)}
	}
}

browser_choose :: proc(v: ^Preview, r: ^sdl.Renderer, copy_only: bool) {
	b := &browser
	if b.selected >= len(b.results) {return}
	row := browser_row(b.results[b.selected])
	path := fmt.tprintf("%s/%s", b.dir, row.name)
	if copy_only || b.classes || row.kind == "File" {
		text := row.name if b.classes else path
		if sdl.SetClipboardText(
			strings.clone_to_cstring(text, context.temp_allocator),
		) {notify(.Info, fmt.tprintf("Copied %s", row.name))}
		return
	}
	if row.folder {browse_directory(path); return}
	close_browser()
	open_document(v, r, path)
}
