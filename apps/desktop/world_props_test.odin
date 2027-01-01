// SPDX-License-Identifier: MPL-2.0
package main

import "core:math"
import "core:testing"

@(test)
eden_orientation :: proc(t: ^testing.T) {
	pose := placement_pose({angles = {0, math.PI / 2, 0}, position = {1, 2, 3}})
	testing.expect(t, abs(pose[2].x - 1) < 0.0001 && abs(pose[0].z + 1) < 0.0001)
	testing.expect(t, pose[3] == [3]f32{1, 2, 3} && sensible_basis(pose))
}
