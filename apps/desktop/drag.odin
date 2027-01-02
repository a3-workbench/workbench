// SPDX-License-Identifier: MPL-2.0
package main

import sdl "vendor:sdl3"

grab_object :: proc(m: ^Mission_Map, a: Region, index: int) {
	if !select_point(m, index, sdl.GetModState(), desk.move) {return}
	reveal_selection = true
	if !desk.move {return}
	hit, ok := terrain_hit(a, active_heights(), desk.camera, desk.x, desk.y)
	if !ok {hit = m.points[index].position}
	m.start = m.points[index].position
	m.anchor = {f64(desk.x), f64(desk.y)}
	m.hit = hit
	m.dragging = true
	begin_formation_drag(m)
	m.from_camera = true
}

camera_drag :: proc(m: ^Mission_Map, e: ^sdl.Event, a: Region) {
	#partial switch e.type {
	case .MOUSE_BUTTON_UP:
		if e.button.button == sdl.BUTTON_LEFT {map_finish(m)}
	case .WINDOW_FOCUS_LOST:
		map_finish(m, true)
	case .MOUSE_MOTION:
		if !inside(a) {return}
		if desk.x == int(m.anchor.x) && desk.y == int(m.anchor.y) {
			m.points[m.selected].position = m.start
			return
		}
		point := &m.points[m.selected]
		if point.kind == "Object" {
			// A dragged unit can hide the very floor it is standing on.
			// Keep the last contact until a fresh surface comes into view.
			if screen_object(a) == Mission_Bit | u32(m.selected) &&
			   sdl.GetModState() & sdl.KMOD_SHIFT == {} {
				ground, ok := on_ground(point.position.x, point.position.z)
				if ok && point.position.y > ground + 0.15 {return}
			}
			if contact, building, valid := floor_pick(m, a, m.selected); building {
				if valid {point.position = contact}
				return
			}
		}
		hit, ok := terrain_hit(a, active_heights(), desk.camera, desk.x, desk.y)
		if !ok {return}
		x := m.start.x + (hit.x - m.hit.x)
		z := m.start.z + (hit.z - m.hit.z)
		initial, _ := on_ground(m.start.x, m.start.z)
		unit := character(point^)
		if unit && m.start.y > initial + 0.15 {x, z = hit.x, hit.z}
		if desk.snap {x = snap_position(x); z = snap_position(z)}
		ground, valid := on_ground(x, z)
		if valid {
			height := m.start.y + (ground - initial)
			if unit {height = ground}
			point.position = {x, height, z}
		}
	}
}
