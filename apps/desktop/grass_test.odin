// SPDX-License-Identifier: MPL-2.0
package main

import "core:testing"

@(test)
grass_placement :: proc(t: ^testing.T) {
	p, seed := grass_cell(202, 84, 0.2)
	again, same := grass_cell(202, 84, 0.2)
	testing.expect(t, p == again && seed == same && p.x >= 40.4 && p.x < 40.6)
	pose := grass_pose(p, 5, seed, 1.25)
	testing.expect(t, pose[3] == [3]f32{f32(p.x), 5, f32(p.y)})
	testing.expect(t, pose[1] == [3]f32{0, 1.25, 0})
	testing.expect(t, abs(pose[0].x * pose[2].z - pose[0].z * pose[2].x - 1.25 * 1.25) < 0.0001)
	testing.expect(t, !grass_textured(nil))
	shape: Shape
	testing.expect(t, !grass_textured(&shape))
}

@(test)
grass_nearest_first :: proc(t: ^testing.T) {
	visited: [9][9]bool
	for r in 0 ..= 4 {
		for k in 0 ..< max(1, 8 * r) {
			x, y := grass_offset(r, k)
			testing.expect(t, max(abs(x), abs(y)) == r)
			testing.expect(t, !visited[x + 4][y + 4])
			visited[x + 4][y + 4] = true
		}
	}
	for row in visited {for cell in row {testing.expect(t, cell)}}
}

@(test)
grass_fade :: proc(t: ^testing.T) {
	near, far := 0, 0
	for i in 0 ..< 256 {
		seed := u32(i)
		testing.expect(t, grass_visible(6, seed) && !grass_visible(26, seed))
		if grass_visible(12, seed) {near += 1}
		if grass_visible(18, seed) {far += 1; testing.expect(t, grass_visible(12, seed))}
	}
	testing.expect(t, near > far && far > 0)
}
