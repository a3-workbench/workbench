// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "../../core/mission"
import "core:testing"

@(test)
grouping_history :: proc(t: ^testing.T) {
	v: Preview
	m := &v.scene
	m.data = transmute([]u8)mission.new_document()
	defer delete(m.points)
	defer history.destroy(&m.history)
	defer waypoint_reset()
	for i in 0 ..< 2 {
		append(&m.points, mission.Entity{id = i, kind = "Object", object_type = "B_Soldier_F"})
	}
	m.selected = 1
	change_groups(&v, []int{0, 1}, false)
	testing.expect(t, m.history.cursor == 1, v.status)
	members := squad_members(m, 0)
	defer delete(members)
	testing.expect(t, len(members) == 2)
	history.step(&m.history, &m.points, false)
	solo := squad_members(m, 0)
	defer delete(solo)
	testing.expect(t, len(solo) == 1)
	history.step(&m.history, &m.points, true)
	testing.expect(t, waypoint_load(m))
	testing.expect(t, len(route_editor.groups) == 1 && route_editor.groups[0].members == 2)
}
