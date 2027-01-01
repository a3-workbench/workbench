// SPDX-License-Identifier: MPL-2.0
package main

import "core:math"
import sdl "vendor:sdl3"

grab_object :: proc(m: ^Mission_Map, a: Region, index: int) {
	m.selected = index
	desk.scroll = max(0, index - 4)
	if !desk.move {return}
	hit, ok := terrain_hit(a, desk.heights, desk.camera, desk.x, desk.y)
	if !ok {return}
	m.start = m.points[index].position
	m.anchor = {f64(desk.x), f64(desk.y)}
	m.hit = hit
	m.dragging = true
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
		hit, ok := terrain_hit(a, desk.heights, desk.camera, desk.x, desk.y)
		if !ok {return}
		x := m.start.x + (hit.x - m.hit.x)
		z := m.start.z + (hit.z - m.hit.z)
		if desk.snap {x = math.round(x); z = math.round(z)}
		ground, valid := on_ground(x, z)
		initial, _ := on_ground(m.start.x, m.start.z)
		if valid {m.points[m.selected].position = {x, m.start.y + (ground - initial), z}}
	}
}
