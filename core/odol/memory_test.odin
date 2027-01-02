// SPDX-License-Identifier: MPL-2.0
package odol

import "../mesh"
import "core:testing"

@(test)
anchor_selection :: proc(t: ^testing.T) {
	data := quad()
	names := [1]string{"pos_deck"}
	points: [1]mesh.Point
	testing.expect(t, !memory_points(data[:], names[:], points[:]))
	put(data[:], 17, 0)
	put(data[:], 21, int(transmute(u32)f32(1e15)))
	// Switch the directory entries so the quad payload is the Memory LOD.
	put(data[:], 256, 350)
	put(data[:], 260, 400)
	put(data[:], 264, 400)
	put(data[:], 268, 1024)
	copy(data[600:608], transmute([]u8)names[0])
	put(data[:], 622, 1)
	put(data[:], 627, 2)
	testing.expect(t, memory_points(data[:], names[:], points[:]))
	testing.expect(t, points[0] == mesh.Point{2, 1, 0})
	put(data[:], 627, 4)
	testing.expect(t, !memory_points(data[:], names[:], points[:]))
}
