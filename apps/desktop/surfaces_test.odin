// SPDX-License-Identifier: MPL-2.0
package main

import "core:testing"

@(test)
bark_and_leaf_opacity :: proc(t: ^testing.T) {
	pixels := [8]u8{90, 81, 74, 0, 83, 73, 67, 3}
	testing.expect(t, !prepare_texture({2, 1, pixels[:]}, "a3\\plants_f\\_bark\\pine_cs.paa"))
	testing.expect(t, pixels[3] == 255 && pixels[7] == 255 && pixels[0] == 90)
	pixels[3], pixels[7] = 0, 1
	testing.expect(t, !prepare_texture({2, 1, pixels[:]}, "floor_co.paa"))
	testing.expect(t, pixels[3] == 255 && pixels[7] == 255)
	pixels[3], pixels[7] = 0, 90
	testing.expect(t, prepare_texture({2, 1, pixels[:]}, "a3\\plants_f\\tree\\pine_ca.paa"))
	testing.expect(t, pixels[3] == 0 && pixels[7] >= 100)
}

@(test)
modded_tree_materials :: proc(t: ^testing.T) {
	testing.expect(t, tree_model("mod\\trees\\pine.p3d"))
	testing.expect(t, tree_model("a3\\plants_f\\tree\\pine.p3d"))
	testing.expect(t, !tree_model("mod\\streets\\road.p3d"))
	pixels := [8]u8{34, 80, 34, 0, 45, 87, 45, 90}
	testing.expect(t, prepare_texture({2, 1, pixels[:]}, "mod\\trees\\data\\pine_ca.paa"))
	testing.expect(t, pixels[3] == 0 && pixels[7] >= 100)
	testing.expect(t, canopy_light(1.4) < 1.15 && canopy_light(0.7) > 0.9)
}
