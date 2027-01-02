// SPDX-License-Identifier: MPL-2.0
package main

import "core:strings"
import "core:testing"

@(test)
brush_round_trip :: proc(t: ^testing.T) {
	grid: [49]f32
	log: [dynamic]Height_Edit
	defer delete(log)
	brush(grid[:], 7, {3, 3}, 3, 0, 2, &log)
	testing.expect(t, grid[24] == 2 && grid[23] > 0 && grid[21] == 0)
	brush(grid[:], 7, {3, 3}, 3, 1, 1, &log)
	testing.expect(t, grid[24] == 1)
	script := terrain_script(log[:], grid[:])
	defer delete(script)
	testing.expect(t, strings.count(script, "[180.0, 0.0, 1.000]") == 1)
	brush(grid[:], 7, {3, 3}, 3, 3, 1, &log)
	testing.expect(t, grid[24] < 1)
	brush(grid[:], 7, {0, 0}, 3, 2, 1, &log)
	for len(log) > 0 {e := pop(&log); grid[e.cell] = e.before}
	testing.expect(t, grid == [49]f32{})
}

@(test)
custom_grid_script :: proc(t: ^testing.T) {
	heights: [16]f32
	heights[6] = 3
	script := terrain_script([]Height_Edit{{cell = 6}}, heights[:], "Island_A", {4, 18, 4.5})
	defer delete(script)
	testing.expect(
		t,
		strings.contains(script, "Island_A") &&
		strings.contains(script, "[9.000000, 4.500000, 3.000]"),
	)
	testing.expect(t, !strings.contains(script, "Altis"))
}
