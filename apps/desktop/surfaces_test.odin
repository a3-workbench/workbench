// SPDX-License-Identifier: MPL-2.0
package main

import "core:testing"

@(test)
bark_and_leaf_opacity :: proc(t: ^testing.T) {
	pixels := [8]u8{90, 81, 74, 0, 83, 73, 67, 3}
	testing.expect(t, !prepare_texture({2, 1, pixels[:]}, "a3\\plants_f\\_bark\\pine_cs.paa"))
	testing.expect(t, pixels[3] == 255 && pixels[7] == 255 && pixels[0] == 90)
	pixels[3], pixels[7] = 0, 90
	testing.expect(t, prepare_texture({2, 1, pixels[:]}, "a3\\plants_f\\tree\\pine_ca.paa"))
	testing.expect(t, pixels[3] == 0 && pixels[7] >= 100)
}
