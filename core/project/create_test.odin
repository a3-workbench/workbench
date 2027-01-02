// SPDX-License-Identifier: MPL-2.0
package project

import "../mission"
import "../workspace"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

@(test)
reject_invalid_names :: proc(t: ^testing.T) {
	for s in ([]string{"", "..", "A/B", "A\\B", "2Bad", "A B", "ax\x00", "COM3", "Prn", "A12345678901234567890123456789012"}) {
		testing.expect(t, !valid_name(s))
	}
	testing.expect(t, valid_name("A3_Test"))
}

@(test)
templates :: proc(t: ^testing.T) {
	dir, err := os.make_directory_temp("", "project example ", context.temp_allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer os.remove_all(dir)
	for kind in Kind {
		name := fmt.tprintf("Project%d", int(kind))
		path, status := create(kind, name, dir)
		testing.expect_value(t, status, "")
		if status != "" {return}
		if kind == .Mission {
			testing.expect_value(t, workspace.detect(path), .Mission)
			bytes, e := os.read_entire_file(
				fmt.tprintf("%s/mission.sqm", path),
				context.temp_allocator,
			)
			testing.expect(
				t,
				e == nil &&
				mission.validate(string(bytes)) == .None &&
				strings.has_suffix(path, ".Altis"),
			)
			units, problem := mission.map_entities(string(bytes))
			defer delete(units)
			testing.expect(t, problem == .None && len(units) == 1)
			if len(units) ==
			   1 {testing.expect(t, units[0].object_type == "B_Soldier_F" && units[0].player == "PLAYER COMMANDER")}
			testing.expect(t, os.is_file(fmt.tprintf("%s/initServer.sqf", path)))
		} else {
			testing.expect_value(t, workspace.detect(path), .HEMTT)
			testing.expect(t, os.is_file(fmt.tprintf("%s/addons/main/config.cpp", path)))
			testing.expect(
				t,
				os.is_file(fmt.tprintf("%s/source/heightmap.asc", path)) == (kind == .Terrain),
			)
		}
		_, again := create(kind, name, dir)
		testing.expect(t, again != "")
	}
}

@(test)
no_replace_even_empty :: proc(t: ^testing.T) {
	dir, err := os.make_directory_temp("", "project_", context.temp_allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer os.remove_all(dir)
	target := fmt.tprintf("%s/Existing", dir)
	testing.expect(t, os.make_directory(target) == nil)
	_, reason := create(.Mod, "Existing", dir)
	testing.expect(t, reason != "" && workspace.detect(target) == .Unknown)
	entries, problem := os.read_directory_by_path(dir, 10, context.allocator)
	defer os.file_info_slice_delete(entries, context.allocator)
	testing.expect(t, problem == nil && len(entries) == 1 && entries[0].name == "Existing")
}

@(test)
custom_world :: proc(t: ^testing.T) {
	root, err := os.make_directory_temp("", "new-world-", context.temp_allocator)
	if err != nil {testing.expect(t, false); return}
	defer os.remove_all(root)
	for bad in ([]string{"", "..", "A/B", "Foo.Bar", "a\\b", "A\";", "a b"}) {
		_, reason := create(.Mission, "Intro", root, bad)
		testing.expect(t, reason != "")
	}
	path, problem := create(.Mission, "Intro", root, "Kunduz_Valley")
	testing.expect(t, problem == "" && strings.has_suffix(path, "Intro.Kunduz_Valley"))
	data, issue := os.read_entire_file(fmt.tprintf("%s/mission.sqm", path), context.temp_allocator)
	testing.expect(t, issue == nil && string(data) == mission.new_document())
}
