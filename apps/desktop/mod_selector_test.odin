// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

@(test)
mod_selector_discovery :: proc(t: ^testing.T) {
	root, err := os.make_directory_temp("", "workbench-mods-", context.temp_allocator)
	if err != nil {testing.expect(t, false); return}
	defer os.remove_all(root)
	old := mod_selector
	mod_selector = {}
	defer {destroy_mod_selection(); mod_selector = old}
	local := fmt.tprintf("%s/@Local unit/Addons", root)
	workshop := fmt.tprintf("%s/workshop/content/107410/1001", root)
	testing.expect(t, os.make_directory_all(local) == nil)
	testing.expect(t, os.make_directory_all(fmt.tprintf("%s/addons", workshop)) == nil)
	data := `name = "Workshop vehicles";`
	testing.expect(
		t,
		os.write_entire_file(fmt.tprintf("%s/meta.cpp", workshop), transmute([]u8)data) == nil,
	)
	discover_mods(root, true)
	discover_mods(os.dir(workshop), false)
	if len(mod_selector.folders) != 2 {testing.expect(t, false); return}
	testing.expect_value(t, mod_selector.folders[1].title, "Workshop vehicles")
	testing.expect_value(t, mod_selector.folders[1].origin, "Workshop")
	testing.expect(t, len(selected_mods()) == 0)
	mod_folder_result(os.dir(local))
	mod_folder_result(local)
	mod_folder_result(workshop)
	paths, total := mod_draft()
	testing.expect(t, total == 2 && valid_selection(paths))
	testing.expect_value(t, paths, fmt.tprintf("%s;%s/addons", local, workshop))
	testing.expect(t, !valid_selection(fmt.tprintf("%s;../addons", paths)))
	testing.expect(t, !valid_selection(fmt.tprintf("%s;\n%s", paths, local)))
	mod_selector.n = copy(mod_selector.filter[:], transmute([]u8)string("vehicles"))
	results := mod_results()
	testing.expect(t, len(results) == 1 && results[0] == 1)
	mod_selector.saved = strings.clone(paths)
	mod_selector.folders[0].enabled = false
	testing.expect(t, selected_mods() == paths)
}

@(test)
mod_selector_titles :: proc(t: ^testing.T) {
	testing.expect_value(t, mod_title("// name = \"example\";\nNAME = \"Test\";"), "Test")
	testing.expect_value(t, mod_title("name = call loadFile \"private\";"), "")
	testing.expect_value(t, mod_title("name = \"missing quote;"), "")
}

@(test)
mod_logo_local_name :: proc(t: ^testing.T) {
	testing.expect(t, mod_logo_name(`logo = "vehicle.PAA";`) == "vehicle.PAA")
	testing.expect(t, mod_logo_name(`picture = "../x.png";`) == "")
	testing.expect(t, mod_logo_name(`logo = "C:\foreign.paa";`) == "")
}
