// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "../../core/mission"
import "../../core/scene"
import "core:testing"

// Placement and overview share pointer and layout state. Exercise them together
// without replacing the renderer preferences read by the relief test.
@(test)
placement_and_local_overview :: proc(t: ^testing.T) {
	defer {
		desk.w, desk.h, desk.right = 0, 0, 0
		desk.x, desk.y, desk.scroll, desk.placing = 0, 0, 0, 0
		desk.action = .None
		desk.move = false
		desk.mode = .Map_View
		desk.camera.center = {}
	}
	desk.w, desk.h, desk.right = 1280, 801, 277
	v := Preview {
		path = "Example.Stratis/mission.sqm",
	}
	m := &v.scene
	source := mission.new_document()
	id, valid := scene.next_id(source)
	testing.expect(t, valid && id == 0)
	m.next_id = id
	m.zoom = 1
	m.selected = -1
	defer history.destroy(&m.history)
	defer delete(m.points)
	position := [3]f64{123.25, 4.5, 678.75}
	testing.expect(t, !place_at(&v, position))
	prop_command(&v, .Choose_Prop, 0)
	placed := place_at(&v, position)
	testing.expect(t, placed && desk.placing == 0 && m.selected == 0 && m.next_id == 1)
	if !placed {return}
	testing.expect(t, map_dirty(m^) && len(m.points) == 1)
	encoded, err := scene.serialize(source, m.points[:], 0)
	defer delete(encoded)
	testing.expect(t, err == .None)
	entities, status := scene.read(encoded)
	defer delete(entities)
	testing.expect(t, status == .None && len(entities) == 1)
	if len(entities) == 1 {
		p := entities[0]
		testing.expect(
			t,
			p.position == position && p.id == id && p.object_type == catalogue[0].class,
		)
	}
	map_action(&v, 0)
	testing.expect(t, len(m.points) == 0 && m.selected == -1 && !map_dirty(m^))
	map_action(&v, 1)
	testing.expect(t, len(m.points) == 1 && m.selected == 0 && map_dirty(m^))
	prop_command(&v, .Remove_Prop, 0)
	testing.expect(t, len(m.points) == 0 && m.selected == -1)
	map_action(&v, 0)
	testing.expect(t, len(m.points) == 1 && m.selected == 0 && m.points[0].position == position)
	map_action(&v, 1)
	testing.expect(t, len(m.points) == 0)
	map_action(&v, 0)
	m.original_count = 1
	prop_command(&v, .Remove_Prop, 0)
	testing.expect(t, len(m.points) == 1)
	check_local_overview(t, &v)
}

check_local_overview :: proc(t: ^testing.T, v: ^Preview) {
	v.scene.origin = {1250, 780}
	v.scene.span = {900, 350}
	o := mini_layout(v)
	testing.expect(t, !o.world && o.center == v.scene.origin && o.scale > 0)
	target := [2]f64{1515, 915}
	pixel := mini_pixel(o, target)
	center := mini_pixel(o, o.center)
	testing.expect(t, pixel.x > center.x && pixel.y < center.y)
	desk.x, desk.y = pixel.x, pixel.y
	desk.mode = .Split
	jump_overview(v)
	for diff in v.scene.center - target {testing.expect(t, abs(diff) * o.scale < 1)}
	testing.expect(t, desk.camera.center == v.scene.center && desk.action == .Overview)
	old := v.scene.center
	desk.mode = .Relief
	desk.x, desk.y = center.x, center.y
	jump_overview(v)
	testing.expect(t, desk.camera.center == o.center && v.scene.center == old)
	desk.mode = .Map_View
	jump_overview(v)
	testing.expect(t, v.scene.center == o.center)
}
