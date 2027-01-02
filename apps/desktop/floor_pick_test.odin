// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "../../core/mission"
import "../../core/raster"
import "../../core/scene"
import "core:fmt"
import "core:testing"
import sdl "vendor:sdl3"

@(test)
floor_contact_limits :: proc(t: ^testing.T) {
	f: raster.Frame
	defer raster.destroy(&f)
	testing.expect(t, raster.begin(&f, 7, 7))
	c := Relief_Camera {
		half_w   = 3.5,
		half_h   = 3.5,
		focal    = 10,
		altitude = 12,
		eye      = {50, 80},
		right    = {1, 0},
		forward  = {0, 1},
		sine     = 1,
	}
	for &id, i in f.ids {id = 9; f.depth[i] = 0.125}
	p, ok := floor_contact(&f, &c, 3, 3, 9, true)
	testing.expect(t, ok && p == {50, 4, 80})
	f.ids[23] = 10
	_, edge := floor_contact(&f, &c, 3, 3, 9, false)
	testing.expect(t, !edge)
	f.ids[23] = 9
	f.depth[23] = 0.25
	_, step := floor_contact(&f, &c, 3, 3, 9, false)
	testing.expect(t, !step)
	f.depth[23] = 0.125
	c.sine = 0
	c.cosine = 1
	_, wall := floor_contact(&f, &c, 3, 3, 9, false)
	testing.expect(t, !wall)
	c.sine = -1
	c.cosine = 0
	_, ceiling := floor_contact(&f, &c, 3, 3, 9, false)
	testing.expect(t, !ceiling)
}

check_building_placement :: proc(t: ^testing.T, a: Region) {
	saved := desk
	defer desk = saved
	old := reveal_selection
	defer reveal_selection = old
	desk.mode = .Relief
	desk.snap = false
	v: Preview
	m := &v.scene
	defer history.destroy(&m.history)
	defer delete(m.points)
	m.zoom = 1
	for id, i in scenery.canvas.ids {
		if id == 0 || int(id) > len(scenery.data.world.objects) {continue}
		o := scenery.data.world.objects[id - 1]
		name := scenery.data.world.models[o.model]
		if !building_detail(name, 0, 1) {continue}
		desk.x, desk.y = a.x + i % a.w, a.y + i / a.w
		p, _, ok := floor_pick(m, a)
		if !ok {continue}
		base, found := on_ground(p.x, p.z)
		if !found || p.y < base + 2 {continue}
		px, py, visible := entity_pixel(a, p, true)
		testing.expect(t, visible && px == desk.x && py == desk.y)
		for prop, idx in catalogue {
			if prop.class == "B_Soldier_F" {desk.placing = idx + 1; break}
		}
		testing.expect(t, place_pointer(&v, a) && len(m.points) == 1)
		if len(m.points) != 1 {return}
		testing.expect(t, m.points[0].position == p && m.points[0].object_type == "B_Soldier_F")
		m.points[0].position.y = base
		m.start = m.points[0].position
		motion: sdl.Event
		motion.type = .MOUSE_MOTION
		camera_drag(m, &motion, a)
		testing.expect(t, m.points[0].position == p)
		data, err := scene.serialize(mission.new_document(), m.points[:], 0)
		defer delete(data)
		testing.expect(t, err == .None)
		entities, status := scene.read(data)
		defer delete(entities)
		testing.expect(t, status == .None && len(entities) == 1)
		if len(entities) != 1 {return}
		for d in entities[0].position - p {testing.expect(t, abs(d) < 0.01)}
		fmt.println("Rifleman placed on", name, p.y - base, "metres above terrain")
		return
	}
	testing.expect(t, false, "No elevated building surface under the Kavala camera")
}
