// SPDX-License-Identifier: MPL-2.0
package terrain

import "core:testing"

@(test)
block_query :: proc(t: ^testing.T) {
	objects: [5]Instance
	objects[0].transform[3] = {-2, 0, 0}
	objects[1].transform[3] = {500, 5, 256}
	objects[2].transform[3] = {520, 0, 265}
	objects[3].transform[3] = {30720, 0, 30720}
	objects[4].transform[3] = {531, 0, 261}
	index := build_index(objects[:])
	defer destroy_index(&index)
	group := nearby(index, 512, 300, 12)
	testing.expect(t, len(group) == 3 && group[0] == 1 && group[1] == 2 && group[2] == 4)
	last := nearby(index, 30719, 30719, 10)
	testing.expect(t, len(last) == 1 && last[0] == 3)
	testing.expect(t, len(nearby(index, 8000, 8000, 20)) == 0)
	testing.expect(t, len(nearby(index, 0, 0, 50000)) == 5)
}
