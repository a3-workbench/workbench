// SPDX-License-Identifier: MPL-2.0
package terrain

import "../pbo"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

// The caller owns both strings. entry is a virtual archive name, never a path
// to open on the host. A loose WRP uses path alone.
World_Source :: struct {
	path, entry: string,
}

destroy_source :: proc(src: ^World_Source) {
	delete(src.path)
	delete(src.entry)
	src^ = {}
}

@(private)
world_name :: proc(record: string) -> string {
	i := len(record)
	for i > 0 && record[i - 1] != '/' && record[i - 1] != '\\' {i -= 1}
	name := record[i:]
	if len(name) <= 4 || !strings.equal_fold(name[len(name) - 4:], ".wrp") {return ""}
	return name[:len(name) - 4]
}

@(private)
archive_world :: proc(path, world: string) -> World_Source {
	if strings.equal_fold(os.ext(path), ".wrp") {
		if strings.equal_fold(world_name(path), world) {return {path = strings.clone(path)}}
		return {}
	}
	table, err := pbo.open_terrain(path)
	if err != "" {return {}}
	defer pbo.destroy(&table)
	config: pbo.Entry
	has_world := false
	for e in table.entries {
		if e.compressed {continue}
		if strings.equal_fold(e.name, "config.bin") {config = e; continue}
		name := world_name(e.name)
		if name == "" {continue}
		has_world = true
		if strings.equal_fold(name, world) {return {strings.clone(path), strings.clone(e.name)}}
	}
	if !has_world || config.stored_size < 16 || config.stored_size > 8 << 20 {return {}}
	file, problem := os.open(path)
	if problem != nil {return {}}
	defer os.close(file)
	data := make([]u8, int(config.stored_size))
	defer delete(data)
	n, read_err := os.read_full_at(file, data, config.offset)
	if read_err != nil || n != len(data) {return {}}
	alias := world_name(config_world(string(data), world))
	if alias != "" {
		for e in table.entries {
			if !e.compressed && strings.equal_fold(world_name(e.name), alias) {
				return {strings.clone(path), strings.clone(e.name)}
			}
		}
	}
	return {}
}

@(private)
World_Search :: struct {
	paths:           [dynamic]string,
	dirs, remaining: int,
}

// Scan only a shallow tree, without following directory symlinks. In game
// installations inspect the base and DLC Addons directories exclusively.
@(private)
world_files :: proc(search: ^World_Search, root: string, depth: int, game := false) {
	if root == "" || len(root) > 4096 || search.dirs == 0 || search.remaining == 0 {return}
	search.dirs -= 1
	files, _ := os.read_directory_by_path(root, min(16384, search.remaining), context.allocator)
	defer os.file_info_slice_delete(files, context.allocator)
	search.remaining -= len(files)
	for file in files {
		if len(search.paths) >= 16384 {return}
		if file.type == .Regular {
			if game {continue}
			ext := os.ext(file.name)
			if strings.equal_fold(ext, ".pbo") || strings.equal_fold(ext, ".wrp") {
				append(&search.paths, fmt.aprintf("%s/%s", root, file.name))
			}
		} else if file.type == .Directory && depth > 0 {
			addons := strings.equal_fold(file.name, "addons")
			if game && depth == 1 && !addons {continue}
			if file.name == "." ||
			   file.name == ".." ||
			   strings.has_prefix(file.name, "!") {continue}
			path := fmt.aprintf("%s/%s", root, file.name)
			defer delete(path)
			world_files(search, path, 0 if addons else depth - 1, game && !addons)
		}
	}
}

@(private)
world_search :: proc(root, world: string, game := false) -> World_Source {
	if root == "" {return {}}
	if os.is_file(root) {
		ext := os.ext(root)
		if strings.equal_fold(ext, ".wrp") ||
		   strings.equal_fold(ext, ".pbo") {return archive_world(root, world)}
		return {}
	}
	search := World_Search {
		dirs      = 4096,
		remaining = 131072,
	}
	defer {
		for path in search.paths {delete(path)}
		delete(search.paths)
	}
	world_files(&search, root, 2 if game else 3, game)
	slice.sort(search.paths[:])
	// A matching filename is only a hint. Several maps are shipped in
	// differently named PBOs. Always verify the actual directory record.
	part := strings.to_lower(world)
	defer delete(part)
	prefix := part
	if i := strings.index_byte(part, '_'); i >= 3 {prefix = part[:i]}
	for pass in 0 ..< 3 {
		for path in search.paths {
			base := strings.to_lower(os.base(path))
			defer delete(base)
			score :=
				0 if strings.contains(base, part) else (1 if strings.contains(base, prefix) else 2)
			if pass != score {continue}
			src := archive_world(path, world)
			if src.path != "" {return src}
		}
	}
	return {}
}

// The mission suffix only filters discovered records. Never join user-
// controlled world names to filesystem paths. Run once per document change.
find_world :: proc(addons, world, extra: string) -> (World_Source, string) {
	if len(world) == 0 ||
	   len(world) > 255 ||
	   !pbo.safe_path(world) ||
	   strings.contains(world, "/") ||
	   strings.contains(world, "\\") {
		return {}, "Invalid mission world name."
	}
	if extra != "" {
		src := world_search(extra, world)
		if src.path != "" {return src, ""}
	}
	if addons != "" {
		if strings.equal_fold(os.base(addons), "addons") &&
		   os.dir(addons) != "" &&
		   os.dir(addons) != "." {
			game := os.dir(addons)
			if src := world_search(game, world, true); src.path != "" {return src, ""}
			common := os.dir(game)
			if strings.equal_fold(os.base(common), "common") {
				mods := fmt.aprintf("%s/workshop/content/107410", os.dir(common))
				defer delete(mods)
				if src := world_search(mods, world); src.path != "" {return src, ""}
			}
		} else if src := world_search(addons, world); src.path != "" {return src, ""}
	}
	return {}, "No matching readable world found. Select the terrain mod directory or PBO."
}
