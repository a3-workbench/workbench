// SPDX-License-Identifier: MPL-2.0
package library

import "core:fmt"
import "core:os"
import "core:testing"

@(test)
mod_inheritance :: proc(t: ^testing.T) {
	idx: Index
	defer destroy(&idx)
	defs := make(Definitions)
	defs["my_soldier"] = {
		class = "My_Soldier",
		base  = "man",
		scope = 2,
		side  = 0,
	}
	defs["man"] = {
		model = "a3/characters/unit.p3d",
		scope = 0,
		side  = 1,
	}
	defs["my_car"] = {
		class = "My_Car",
		scope = 2,
		model = "my_pack/car.p3d",
	}
	defs["private"] = {
		class = "Private",
		scope = 1,
		model = "my_pack/car.p3d",
	}
	defer delete(defs)
	resolve_classes(&idx, defs)
	testing.expect(t, len(idx.placeable) == 2)
	for item in idx.placeable {
		testing.expect(
			t,
			(item.class == "My_Soldier" && item.side == "East") ||
			(item.class == "My_Car" && item.side == ""),
		)
	}
}

@(test)
installed_unit_mod :: proc(t: ^testing.T) {
	mods := os.get_env("A3WB_TEST_UNITS", context.temp_allocator)
	if mods == "" {return}
	idx := open(os.get_env("A3WB_TEST_ALTIS", context.temp_allocator))
	defer destroy(&idx)
	base := len(idx.archives)
	mount_dependencies(&idx, mods)
	load_classes(&idx, base)
	units, readable := 0, 0
	for item in idx.placeable {
		if item.side == "" {continue}
		units += 1
		if readable > 0 {continue}
		slot, ok := model_slot(&idx, item.class)
		if !ok {continue}
		data, found := read_model(&idx, idx.paths[slot])
		if found {readable += 1; fmt.eprintln(item.class, item.side, idx.paths[slot])}
		delete(data)
	}
	fmt.eprintln(
		len(idx.archives) - base,
		"mod archives",
		len(idx.placeable),
		"placeable classes",
		units,
		"units",
	)
	testing.expect(t, readable > 0)
}
