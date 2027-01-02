// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "../../core/scene"
import "core:math"
import "core:testing"

@(test)
formation_roundtrip :: proc(t: ^testing.T) {
	source, err := mission.append_props(
		mission.new_document(),
		[]mission.Entity {
			{id = 1, kind = "Object", object_type = "B_Soldier_F", position = {100, 6, 30}},
			{id = 2, kind = "Object", object_type = "B_Soldier_F", position = {110, 6, 30}},
		},
	)
	testing.expect(t, err == .None)
	if err != .None {return}
	v: Preview
	defer destroy_preview(&v)
	if !open_data(
		&v,
		"Formation.VR/mission.sqm",
		transmute([]u8)source,
	) {testing.expect(t, false); return}
	m := &v.scene
	update_selection(m, 0, false, false)
	update_selection(m, 1, true, false)
	testing.expect(t, m.selected == 1 && m.companions[0])
	formation_command(&v, .Join_Group)
	testing.expect(t, m.points[0].squad != 0, v.status)
	formation_command(&v, .Toggle_Sync)
	testing.expect(t, len(m.links.rows) == 1, v.status)
	testing.expect(t, rotate_formation(m, selected_points(m), math.PI / 2))
	testing.expect(t, m.points[0].position == [3]f64{105, 6, 35})
	result, ok := encode_map(m)
	defer delete(result)
	testing.expect(t, ok)
	if !ok {return}
	items, problem := scene.read(result)
	defer delete(items)
	testing.expect(t, problem == .None && len(items) == 2)
	for item in items {
		testing.expect(t, abs(item.angles.y - math.PI / 2) < 1e-7)
		testing.expect(t, item.position == m.points[item.id - 1].position)
	}
	map_action(&v, 0)
	testing.expect(t, m.points[0].position.x == 100 && m.points[1].yaw_delta == 0)
	map_action(&v, 1)
	testing.expect(t, m.points[0].position.x == 105)
	formation_command(&v, .Select_Group)
	testing.expect(t, len(m.companions) == 1, v.status)
	m.start = m.points[m.selected].position
	m.dragging = true
	begin_formation_drag(m)
	m.points[m.selected].position.x += 5
	follow_drag(m)
	testing.expect(t, m.points[0].position.x == 110)
	map_finish(m, true)
	testing.expect(t, m.points[0].position.x == 105 && m.points[1].position.x == 105)
	update_selection(m, 0, false, false)
	formation_command(&v, .Rotate_Left)
	testing.expect(
		t,
		abs(m.points[0].yaw_delta - 5 * math.PI / 12) < 1e-7 &&
		m.points[1].yaw_delta == math.PI / 2,
	)
}
