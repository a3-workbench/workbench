// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:strings"
import "core:testing"

@(test)
building_ranges :: proc(t: ^testing.T) {
	house :: "a3\\structures_f\\households\\stone_house.p3d"
	testing.expect(t, building_detail(house, 30, 90))
	testing.expect(t, !building_detail(house, 50, 90))
	testing.expect(t, building_detail(house, 50, 185))
	testing.expect(t, !building_detail(house, -5, 0))
	testing.expect(t, !building_detail("a3\\plants_f\\tree\\pine.p3d", 25, 90))
}

// Installed Altis only. Verify the detail upgrade actually changes the mesh,
// rather than merely allocating a second copy of the exterior shell.
check_building_mesh :: proc(t: ^testing.T, s: ^Scenery) {
	for path, i in s.data.world.models {
		if !strings.contains(path, "i_house_small_") || !building_detail(path, 20, 90) {continue}
		low := load_shape(s, i * World_LODs, path)
		if low == nil {continue}
		count := len(low.geometry.faces)
		high := load_shape(s, i * World_LODs + 2, path)
		if high == nil || len(high.geometry.faces) <= count {continue}
		fmt.println(
			"Building",
			path,
			count,
			"distant faces,",
			len(high.geometry.faces),
			"close faces",
		)
		testing.expect(t, len(high.materials.uv) == len(high.geometry.vertices))
		return
	}
	testing.expect(t, false, "Missing detailed Altis house")
}
