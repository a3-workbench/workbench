// SPDX-License-Identifier: MPL-2.0
package project

import "core:fmt"
import "core:os"
import "core:strings"

Kind :: enum {
	Mission,
	Mod,
	Terrain,
}

valid_name :: proc(name: string) -> bool {
	if len(name) == 0 || len(name) > 32 {return false}
	for c, i in name {
		if ('a' <= c && c <= 'z') || ('A' <= c && c <= 'Z') {continue}
		if i == 0 || !(c == '_' || ('0' <= c && c <= '9')) {return false}
	}
	lower := strings.to_lower(name, context.temp_allocator)
	switch lower {
	case "con", "prn", "aux", "nul":
		return false
	}
	if len(lower) == 4 &&
	   (lower[:3] == "com" || lower[:3] == "lpt") &&
	   lower[3] >= '1' &&
	   lower[3] <= '9' {return false}
	return true
}

folder :: proc(kind: Kind, name: string) -> string {
	if kind == .Mission {return fmt.tprintf("%s.Altis", name)}
	return name
}

// The resulting path uses the temporary allocator. No folders outside the
// requested existing parent are created, including on failure.
create :: proc(kind: Kind, name, parent: string) -> (string, string) {
	if !valid_name(
		name,
	) {return "", "Use a letter first and up to 32 letters, digits or underscores. Avoid reserved names."}
	if parent == "" || strings.index_byte(parent, 0) >= 0 || !os.is_dir(parent) {
		return "", "Choose an existing parent folder."
	}
	target := fmt.tprintf("%s/%s", parent, folder(kind, name))
	stage, err := os.make_directory_temp(parent, ".a3wb-", context.temp_allocator)
	if err != nil {return "", "Cannot create a folder here."}
	created := false
	defer if !created {_ = os.remove_all(stage)}
	switch kind {
	case .Mission:
		created = mission_files(stage, name)
	case .Mod, .Terrain:
		created = addon_files(stage, name, kind == .Terrain)
	}
	if !created {return "", "Could not write the project files."}
	created = publish(stage, target)
	if !created {return "", "The folder already exists or the file system cannot create it atomically."}
	return target, ""
}
