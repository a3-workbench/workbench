// SPDX-License-Identifier: MPL-2.0
package terrain

import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"

@(test)
discover_worlds :: proc(t: ^testing.T) {
	root, err := os.make_directory_temp("", "worlds-", context.temp_allocator)
	if err != nil {testing.expect(t, false); return}
	defer os.remove_all(root)
	game := fmt.tprintf("%s/common/game", root)
	addons := fmt.tprintf("%s/Addons", game)
	dlc := fmt.tprintf("%s/Expansion/aDdOns", game)
	mod := fmt.tprintf("%s/workshop/content/107410/123/ADDONS", root)
	for dir in ([]string{addons, dlc, mod}) {testing.expect(t, os.make_directory_all(dir) == nil)}
	path := fmt.tprintf("%s/archive.PBO", dlc)
	modpath := fmt.tprintf("%s/Island.WRP", mod)
	name :: "nested\\Island.wrp"
	header: [len(name) + 42]u8
	copy(header[:], name)
	testing.expect(t, os.write_entire_file(path, header[:]) == nil)
	testing.expect(t, os.write_entire_file(modpath, []u8{1}) == nil)
	for choice in ([]string{"", path, game}) {
		src, problem := find_world(addons, "isLand", choice)
		defer destroy_source(&src)
		testing.expect_value(t, problem, "")
		testing.expect_value(t, src.entry, name)
	}
	for choice in ([]string{mod, modpath}) {
		src, problem := find_world(addons, "island", choice)
		defer destroy_source(&src)
		testing.expect_value(t, problem, "")
		testing.expect_value(t, src.path, modpath)
		testing.expect(t, src.entry == "")
	}
	_ = os.remove(path)
	src, problem := find_world(addons, "island", "")
	defer destroy_source(&src)
	testing.expect(t, problem == "" && src.entry == "")
	for invalid in ([]string{"", "..", "a/b", "x\\y", "Missing"}) {
		fail, reason := find_world(addons, invalid, mod)
		defer destroy_source(&fail)
		testing.expect(t, reason != "" && fail.path == "")
	}
}

@(test)
world_alias :: proc(t: ^testing.T) {
	data :=
		"\x00raP\x00\x00\x00\x00\x08\x00\x00\x00\x00\x00\x00\x00" +
		"\x00\x01\x00CfgWorlds\x00\x21\x00\x00\x00" +
		"\x00\x01\x00Alias\x00\x2e\x00\x00\x00" +
		"\x00\x01\x01\x00worldName\x00Mod\\Island.wrp\x00"
	testing.expect_value(t, config_world(data, "alias"), "Mod\\Island.wrp")
	for i in 0 ..< len(data) {testing.expect(t, config_world(data[:i], "Alias") == "")}
}

@(test)
discover_installed :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_WORLDS", context.temp_allocator)
	if root == "" {return}
	names := os.get_env("A3WB_TEST_WORLD_NAMES", context.temp_allocator)
	if names == "" {names = "Altis Malden Enoch Tanoa VR Stratis"}
	worlds := strings.fields(names, context.temp_allocator)
	for world in worlds {
		src, reason := find_world(root, world, "")
		defer destroy_source(&src)
		fmt.eprintln(world, src.entry, reason)
		testing.expect(t, src.path != "")
	}
}
