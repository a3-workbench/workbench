// SPDX-License-Identifier: MPL-2.0
package library

import "../pbo"
import "core:fmt"
import "core:os"
import "core:strings"

Max_Model_Size :: 32 << 20
Max_Models :: 65_536
Max_Archives :: 1024
Max_Path :: 512

Archive :: struct {
	path:   string,
	size:   i64,
	loaded: bool,
}

Record :: struct {
	archive, mount_length: int,
	offset:                i64,
	size:                  int,
}

Index :: struct {
	placeable: [dynamic]Placeable,
	classes:   map[string]int,
	paths:     [dynamic]string,
	archives:  [dynamic]Archive,
	prefixes:  map[string]int,
	models:    map[string]Record,
	textures:  map[string]Record,
}

destroy :: proc(index: ^Index) {
	for item in index.placeable {delete(item.class); delete(item.title)}
	delete(index.placeable)
	for key in index.classes {delete(key)}
	delete(index.classes)
	for path in index.paths {delete(path)}
	delete(index.paths)
	for a in index.archives {delete(a.path)}
	delete(index.archives)
	for key in index.prefixes {delete(key)}
	delete(index.prefixes)
	for key in index.models {delete(key)}
	delete(index.models)
	for key in index.textures {delete(key)}
	delete(index.textures)
	index^ = {}
}

// Normalize virtual names only. A model name never becomes a host pathname.
canonical :: proc(name: string) -> string {
	name := name
	if len(name) == 0 || len(name) > Max_Path {return ""}
	if name[0] == '\\' || name[0] == '/' {name = name[1:]}
	buf: [Max_Path]byte
	for i in 0 ..< len(name) {
		c := name[i]
		if c < 32 || c > 126 || c == ':' {return ""}
		if c == '\\' {c = '/'}
		if c >= 'A' && c <= 'Z' {c += 'a' - 'A'}
		buf[i] = c
	}
	key := string(buf[:len(name)])
	if !pbo.safe_path(key) {return ""}
	return strings.clone(key)
}

// Probe only the property block at startup. Full directory tables can be
// megabytes long and most of the installed archives contain no scenery.
archive_prefix :: proc(path: string) -> string {
	file, err := os.open(path)
	if err != nil {return ""}
	defer os.close(file)
	buf: [4096]byte
	n, _ := os.read_full(file, buf[:])
	if n < 22 || string(buf[:5]) != "\x00sreV" {return ""}
	cursor := 21
	for cursor < n {
		key, ok := pbo.cstring_field(buf[:n], &cursor)
		if !ok || key == "" {break}
		value, valid := pbo.cstring_field(buf[:n], &cursor)
		if !valid {break}
		if strings.equal_fold(key, "prefix") {return canonical(value)}
	}
	return ""
}

open :: proc(addons: string) -> Index {
	idx: Index
	mount_folder(&idx, addons, true)
	return idx
}

// Caller supplies the host archive found by terrain discovery. Virtual names
// inside a WRP, PBO or model never participate in directory selection.
mount_world :: proc(idx: ^Index, path: string) {
	if !strings.equal_fold(os.ext(path), ".pbo") || !os.is_file(path) {return}
	mount_folder(idx, os.dir(path), false)
}

// Explicit dependency folders are host settings, never read from a WRP.
mount_dependencies :: proc(idx: ^Index, folders: string) {
	if len(folders) == 0 || len(folders) > 32768 {return}
	paths := strings.split_n(folders, ";", 33)
	defer delete(paths)
	for path in paths[:min(32, len(paths))] {
		if !os.is_dir(path) {continue}
		if strings.equal_fold(os.base(path), "addons") {mount_folder(idx, path, false); continue}
		for suffix in ([]string{"addons", "Addons"}) {
			dir := fmt.tprintf("%s/%s", path, suffix)
			if os.is_dir(dir) {mount_folder(idx, dir, false); break}
		}
	}
}

@(private)
mount_folder :: proc(idx: ^Index, addons: string, base_only: bool) {
	if addons == "" {return}
	files, _ := os.read_directory_by_path(addons, 8192, context.allocator)
	defer os.file_info_slice_delete(files, context.allocator)
	for file in files {
		if len(idx.archives) >= Max_Archives {break}
		name := file.name
		if file.type != .Regular ||
		   len(name) < 5 ||
		   !strings.equal_fold(name[len(name) - 4:], ".pbo") {continue}
		path := fmt.aprintf("%s/%s", addons, name)
		prefix := archive_prefix(path)
		if prefix == "" ||
		   (base_only && !(prefix == "a3" || strings.has_prefix(prefix, "a3/"))) ||
		   prefix in idx.prefixes {
			delete(prefix)
			delete(path)
			continue
		}
		idx.prefixes[prefix] = len(idx.archives)
		append(&idx.archives, Archive{path = path, size = file.size})
	}
}

load_directory :: proc(idx: ^Index, prefix: string, i: int) {
	a := &idx.archives[i]
	a.loaded = true
	if len(idx.models) >= Max_Models && len(idx.textures) >= Max_Textures {return}
	table, problem := pbo.open_terrain(a.path)
	if problem != "" {return}
	defer pbo.destroy(&table)
	for entry in table.entries {
		if len(idx.models) >= Max_Models && len(idx.textures) >= Max_Textures {break}
		name := entry.name
		if entry.compressed ||
		   entry.stored_size < 4 ||
		   entry.stored_size > Max_Model_Size ||
		   len(name) < 5 ||
		   len(name) + len(prefix) + 1 > Max_Path {continue}
		table_ptr := &idx.models
		suffix := name[len(name) - 4:]
		if strings.equal_fold(suffix, ".paa") {
			if len(idx.textures) >= Max_Textures {continue}
			table_ptr = &idx.textures
		} else if !strings.equal_fold(suffix, ".p3d") || len(idx.models) >= Max_Models {continue}
		relative := canonical(name)
		if relative == "" {continue}
		key := fmt.aprintf("%s/%s", prefix, relative)
		delete(relative)
		record := Record{i, len(prefix), entry.offset, int(entry.stored_size)}
		if prior, exists := table_ptr^[key]; exists {
			// A parent mount may have been opened first for a different path.
			if prior.mount_length < len(prefix) {current := &table_ptr^[key]; current^ = record}
			delete(key)
			continue
		}
		table_ptr^[key] = record
	}
}

// The caller closes the file. The path is only ever used as a virtual key.
open_record :: proc(idx: ^Index, path, suffix: string) -> (^os.File, Record) {
	key := canonical(path)
	defer delete(key)
	if key == "" || !strings.has_suffix(key, suffix) {return nil, {}}
	prefix := key
	for {
		slash := strings.last_index_byte(prefix, '/')
		if slash < 0 {return nil, {}}
		prefix = prefix[:slash]
		i, found := idx.prefixes[prefix]
		if !found {continue}
		if !idx.archives[i].loaded {load_directory(idx, prefix, i)}
		record, ok := idx.models[key]
		if suffix == ".paa" {record, ok = idx.textures[key]}
		if !ok {continue}
		a := idx.archives[record.archive]
		file, err := os.open(a.path)
		if err != nil {return nil, {}}
		size, problem := os.file_size(file)
		if problem != nil || size != a.size {os.close(file); return nil, {}}
		return file, record
	}
}

// The caller owns the returned bytes. Missing, compressed and oversized
// models are unavailable. Look up nested mounts before their parents.
read_model :: proc(idx: ^Index, path: string) -> ([]u8, bool) {
	file, model := open_record(idx, path, ".p3d")
	if file == nil {return nil, false}
	defer os.close(file)
	bytes := make([]u8, model.size)
	n, read_err := os.read_full_at(file, bytes, model.offset)
	if read_err != nil || n != model.size {delete(bytes); return nil, false}
	return bytes, true
}

// Official expansion PBOs live beside the game's Addons directory.
// Keep user-selected and Creator DLC content opt-in.
mount_expansions :: proc(idx: ^Index, addons: string) {
	if !strings.equal_fold(os.base(addons), "addons") ||
	   !os.is_file(fmt.tprintf("%s/characters_f.pbo", addons)) {return}
	for dir in ([?]string{"Jets", "Heli", "Tank", "Expansion", "Enoch", "Mark", "Argo", "Orange", "Kart", "Tacops", "AoW"}) {
		folder := fmt.tprintf("%s/%s/Addons", os.dir(addons), dir)
		if os.is_dir(folder) {mount_folder(idx, folder, true)}
	}
}
