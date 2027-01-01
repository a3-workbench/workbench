// SPDX-License-Identifier: MPL-2.0
package library

import "../pbo"
import "../rap"
import "core:os"
import "core:strings"

Class_Limit :: 32768
Path_Limit :: 8192

@(private)
Definition :: struct {
	base, model: string,
}

@(private)
Definitions :: map[string]Definition

@(private)
release_classes :: proc(defs: Definitions) {
	for name, d in defs {delete(name); delete(d.base); delete(d.model)}
	delete(defs)
}

// Parse the immediate CfgVehicles declarations only. Skip unused fields
// without evaluating expressions or consulting the host file system.
@(private)
field :: proc(r: ^rap.Reader) -> (name, value: string, child: int) {
	switch rap.octet(r) {
	case 0:
		name = rap.text(r)
		child = rap.word(r)
		if child < r.at || child >= len(r.data) {r.err = .Malformed}
	case 1:
		kind := rap.octet(r)
		name = rap.text(r)
		if kind == 0 {value = rap.text(r)} else {rap.skip_value(r, kind, 0)}
	case 2:
		rap.text(r)
		rap.skip_value(r, 3, 0)
	case 3, 4:
		rap.text(r)
	case 5:
		rap.word(r)
		rap.text(r)
		rap.skip_value(r, 3, 0)
	case:
		r.err = .Malformed
	}
	return
}

@(private)
read_definition :: proc(defs: ^Definitions, r: ^rap.Reader, name: string, at: int) {
	if len(name) == 0 || len(name) > 160 || len(defs^) >= Class_Limit {return}
	cursor := r.at
	defer r.at = cursor
	r.at = at
	base := rap.text(r)
	n := rap.count(r)
	if len(base) > 160 || n == 0 {return}
	model := ""
	for _ in 0 ..< n {
		key, val, _ := field(r)
		if r.err != .None {return}
		if len(key) == 5 && strings.equal_fold(key, "model") {
			model = val
			break
		}
	}
	if model == "" && base == "" {return}
	key := strings.to_lower(name)
	prior, found := defs^[key]
	if found && (prior.model != "" || model == "") {delete(key); return}
	path := canonical(model)
	if path != "" && !strings.has_suffix(path, ".p3d") {
		extended := strings.concatenate({path, ".p3d"})
		delete(path)
		path = extended
	}
	if found {
		ptr := &defs^[key]
		delete(ptr.base)
		ptr^ = {strings.to_lower(base), path}
		delete(key)
	} else {defs^[key] = {strings.to_lower(base), path}}
}

@(private)
read_classes :: proc(defs: ^Definitions, source: string) {
	if len(source) < 20 || source[:4] != "\x00raP" {return}
	r := rap.Reader {
		data   = source,
		at     = 16,
		budget = 300000,
	}
	rap.text(&r)
	n := rap.count(&r)
	for _ in 0 ..< n {
		name, _, at := field(&r)
		if r.err != .None {return}
		if at == 0 || !strings.equal_fold(name, "CfgVehicles") {continue}
		r.at = at
		rap.text(&r)
		count := rap.count(&r)
		for _ in 0 ..< count {
			class, _, offset := field(&r)
			if r.err != .None {return}
			if offset != 0 {read_definition(defs, &r, class, offset)}
		}
		return
	}
}

@(private)
class_archive :: proc(defs: ^Definitions, path: string, budget: ^int, list: ^Class_List = nil) {
	table, issue := pbo.open(path)
	if issue != "" {return}
	defer pbo.destroy(&table)
	file, err := os.open(path)
	if err != nil {return}
	defer os.close(file)
	for entry in table.entries {
		size := int(entry.stored_size)
		if entry.compressed || size < 20 || size > 8 << 20 || size > budget^ {continue}
		base := entry.name[strings.last_index_byte(entry.name, '\\') + 1:]
		if !strings.equal_fold(base, "config.bin") {continue}
		budget^ -= size
		buf := make([]u8, size)
		n, read_err := os.read_full_at(file, buf, entry.offset)
		if read_err == nil &&
		   n ==
			   size {if list != nil {read_catalogue(list, string(buf), os.base(path))} else {read_classes(defs, string(buf))}}
		delete(buf)
	}
}

@(private)
resolve_classes :: proc(idx: ^Index, defs: Definitions) {
	slots: map[string]int
	defer delete(slots)
	for name, d in defs {
		current := d
		for _ in 0 ..< 32 {
			if current.model != "" {
				if !strings.has_prefix(current.model, "a3/") {break}
				i, exists := slots[current.model]
				if !exists {
					if len(idx.paths) >= Path_Limit {break}
					i = len(idx.paths)
					append(&idx.paths, strings.clone(current.model))
					slots[current.model] = i
				}
				idx.classes[strings.clone(name)] = i
				break
			}
			if current.base == "" || current.base == name {break}
			current = defs[current.base]
		}
	}
}

// Run once in the scenery loader, before publishing the index to the UI.
load_classes :: proc(idx: ^Index) {
	if len(idx.paths) > 0 {return}
	defs := make(Definitions)
	defer release_classes(defs)
	for prop in prop_models {defs[strings.to_lower(prop.class)] = {
			model = canonical(prop.path),
		}}
	budget := 96 << 20
	for archive in idx.archives {
		name := os.base(archive.path)
		for prefix in ([]string{"characters_", "soft_", "air_", "boat_", "armor_", "structures_", "weapons_", "static_", "drones_", "supplies_", "signs_", "animals_", "furniture_", "plants_", "rocks_"}) {
			if len(name) > len(prefix) && strings.equal_fold(name[:len(prefix)], prefix) {
				class_archive(&defs, archive.path, &budget)
				break
			}
		}
	}
	resolve_classes(idx, defs)
}

model_slot :: proc(idx: ^Index, class: string) -> (int, bool) {
	if len(class) == 0 || len(class) > 160 {return 0, false}
	key: [160]u8
	for i in 0 ..< len(class) {
		c := class[i]
		if c >= 'A' && c <= 'Z' {c += 'a' - 'A'}
		key[i] = c
	}
	i, ok := idx.classes[string(key[:len(class)])]
	return i, ok
}
