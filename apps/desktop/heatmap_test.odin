// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "core:testing"

@(test)
heatmap_grouping :: proc(t: ^testing.T) {
	m: Mission_Map
	defer delete(m.points)
	append(&m.points, mission.Entity{kind = "Marker", position = {-0.5, 0, 0}})
	append(
		&m.points,
		mission.Entity{kind = "Object", object_type = "B_Soldier_F", position = {2, 1, 3}},
	)
	append(
		&m.points,
		mission.Entity {
			kind = "Object",
			object_type = "Land_CargoBox_V1_F",
			position = {9.99, 12, 8},
		},
	)
	append(&m.points, mission.Entity{kind = "Trigger", position = {10, 0, 0}})
	cells := make(map[Heat_Key]int)
	defer delete(cells)
	h := heat_counts(&m, 0, 10, &cells)
	testing.expect(t, h.total == 4 && h.peak == 2)
	testing.expect(t, h.peak_center == [2]f64{5, 5})
	testing.expect(
		t,
		cells[Heat_Key{-1, 0}] == 1 && cells[Heat_Key{0, 0}] == 2 && cells[Heat_Key{1, 0}] == 1,
	)
	clear(&cells)
	h = heat_counts(&m, 2, 10, &cells)
	testing.expect(t, h.total == 1 && h.peak == 1 && cells[Heat_Key{0, 0}] == 1)
	clear(&cells)
	h = heat_counts(&m, 1, 10, &cells)
	testing.expect(t, h.total == 0 && len(cells) == 0)
}

@(test)
heatmap_controls :: proc(t: ^testing.T) {
	old := desk
	defer {desk = old}
	desk = {
		mode = .Split,
	}
	v: Preview
	execute(&v, .Heatmap)
	testing.expect(t, desk.heat.enabled && desk.mode == .Split)
	execute(&v, .Heatmap, 1)
	execute(&v, .Heatmap, 2)
	testing.expect(t, desk.heat.filter == 1 && heat_width(1, desk.heat.size) == 10)
	execute(&v, .Heatmap, 7)
	testing.expect(t, desk.heat.bins)
	execute(&v, .Heatmap, 6)
	testing.expect(t, !desk.heat.bins)
	execute(&v, .Heatmap, 3)
	testing.expect(t, !desk.heat.enabled)
	testing.expect(t, heat_width(1, 0) == 50 && heat_width(0.01, 0) == 5000)
	testing.expect(t, heat_band(1) == 0 && heat_band(16) == 4)
	a := Region{10, 20, 200, 200}
	testing.expect(t, heat_region({0, 0}, a, {0, 0}, 2, 10) == Region{110, 100, 20, 20})
	testing.expect(t, heat_region({0, 0}, a, {0, 0}, 2, 100) == Region{110, 20, 100, 100})
}

@(test)
smooth_density :: proc(t: ^testing.T) {
	field: [49]f32
	heat_splat(field[:], 7, 7, 3, 3, 3, 5)
	testing.expect(
		t,
		field[24] == 5 && field[23] == field[25] && field[23] > field[22] && field[21] == 0,
	)
	heat_splat(field[:], 7, 7, 2, 3, 3, 2)
	testing.expect(t, field[24] == 5 && heat_pixel(field[24])[3] > heat_pixel(field[22])[3])
	testing.expect(t, heat_pixel(0) == [4]u8{})
}
