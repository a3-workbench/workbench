// SPDX-License-Identifier: MPL-2.0
package library

import "../rap"
import "core:slice"
import "core:strings"

Class_Entry :: struct {
	name, group, archive: string,
}
Class_List :: struct {
	items: [dynamic]Class_Entry,
	seen:  map[string]bool,
}

destroy_list :: proc(list: ^Class_List) {
	for item in list.items {delete(item.name); delete(item.archive)}
	for key in list.seen {delete(key)}
	delete(list.seen)
	delete(list.items)
	list^ = {}
}

categories := [?]string {
	"CfgVehicles",
	"CfgWeapons",
	"CfgMagazines",
	"CfgAmmo",
	"CfgGlasses",
	"CfgMarkers",
	"CfgMarkerBrushes",
	"CfgSounds",
	"CfgMovesBasic",
	"CfgWorlds",
	"CfgFaces",
	"CfgPatches",
	"CfgGroups",
	"CfgMusic",
	"CfgAnimations",
	"CfgFunctions",
}

read_catalogue :: proc(list: ^Class_List, source, archive: string) {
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
		if at == 0 {continue}
		for group in categories {
			if !strings.equal_fold(name, group) {continue}
			cursor := r.at
			r.at = at
			rap.text(&r)
			count := rap.count(&r)
			for _ in 0 ..< count {
				class, _, offset := field(&r)
				if r.err != .None || len(list.items) >= 65536 {return}
				if offset == 0 || len(class) == 0 || len(class) > 160 {continue}
				key := strings.to_lower(
					strings.concatenate({group, "/", class}, context.temp_allocator),
				)
				if key in list.seen {delete(key); continue}
				list.seen[key] = true
				append(
					&list.items,
					Class_Entry{strings.clone(class), group, strings.clone(archive)},
				)
			}
			r.at = cursor
			break
		}
	}
}

class_less :: proc(a, b: Class_Entry) -> bool {
	if a.group != b.group {return a.group < b.group}
	return a.name < b.name
}

browse :: proc(dir: string, mods := "") -> Class_List {
	result: Class_List
	index := open(dir)
	defer destroy(&index)
	mount_dependencies(&index, mods)
	budget := 192 << 20
	for archive in index.archives {
		if budget <= 0 || len(result.items) >= 65536 {break}
		class_archive(nil, archive.path, &budget, &result)
	}
	slice.sort_by(result.items[:], class_less)
	return result
}
