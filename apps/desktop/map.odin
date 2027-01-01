// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/input"
import "../../core/mission"
import "../../core/rap"
import "core:strings"
import sdl "vendor:sdl3"

Mission_Map :: struct {
	data:           []u8,
	points:         [dynamic]mission.Entity,
	center, origin: [2]f64,
	span:           [2]f64,
	zoom:           f64,
	selected:       int,
	pan:            bool,
}

open_map :: proc(view: ^Preview, path: string) -> bool {
	data, ok := input.read(path, 32 << 20)
	if !ok {view.status = "Cannot read mission (32 MiB limit)."; return false}
	next := Mission_Map {
		data     = data,
		zoom     = 1,
		selected = -1,
	}
	source := string(data)
	if strings.has_prefix(source, "\x00raP") {
		items, err := rap.map_entities(source)
		defer delete(items)
		if err != .None {delete(data); view.status = "Unsupported binary mission."; return false}
		for item in items {
			append(
				&next.points,
				mission.Entity {
					id = item.id,
					kind = item.kind,
					object_type = item.object_type,
					position = item.position,
				},
			)
		}
	} else {
		points, err := mission.map_entities(source)
		if err !=
		   .None {delete(data); delete(points); view.status = "Invalid text mission."; return false}
		next.points = points
	}
	low, high: [2]f64
	for p, i in next.points {
		pos := [2]f64{p.position[0], p.position[2]}
		for v, j in pos {
			if !(v >= -1e8 && v <= 1e8) {
				delete(
					next.points,
				); delete(data); view.status = "Invalid map coordinate."; return false
			}
			if i == 0 || v < low[j] {low[j] = v}
			if i == 0 || v > high[j] {high[j] = v}
		}
	}
	next.span = high - low
	next.center = (high + low) * 0.5
	next.origin = next.center
	name := strings.clone(path)
	destroy_preview(view)
	view^ = Preview {
		scene = next,
		path  = name,
	}
	return true
}

map_scale :: proc(scene: ^Mission_Map, w, h: int) -> f64 {
	return(
		min(
			f64(max(1, w - 80)) / max(50, scene.span.x),
			f64(max(1, h - 150)) / max(50, scene.span.y),
		) *
		scene.zoom \
	)
}

project :: proc(p: mission.Entity, center: [2]f64, scale: f64, w, h: int) -> (int, int) {
	return w / 2 + int((p.position[0] - center.x) * scale),
		h / 2 - int((p.position[2] - center.y) * scale)
}

map_event :: proc(m: ^Mission_Map, r: ^sdl.Renderer, e: ^sdl.Event) {
	if !sdl.ConvertEventToRenderCoordinates(r, e) {return}
	rw, rh: i32
	if !sdl.GetRenderOutputSize(r, &rw, &rh) {return}
	w, h := int(rw), int(rh)
	scale := map_scale(m, w, h)
	#partial switch e.type {
	case .MOUSE_WHEEL:
		delta := e.wheel.y
		if e.wheel.direction == .FLIPPED {delta = -delta}
		m.zoom = clamp(m.zoom * (1 + 0.2 * f64(clamp(delta, -3, 3))), 0.25, 1024)
		offset := [2]f64{f64(e.wheel.mouse_x) - f64(w / 2), f64(h / 2) - f64(e.wheel.mouse_y)}
		m.center += offset * (1 / scale - 1 / map_scale(m, w, h))
	case .MOUSE_BUTTON_DOWN:
		if e.button.button != sdl.BUTTON_LEFT {return}
		if e.button.clicks == 2 {m.zoom = 1; m.center = m.origin; return}
		m.selected = -1
		best := 121
		for p, i in m.points {
			x, y := project(p, m.center, scale, w, h)
			dx, dy := x - int(e.button.x), y - int(e.button.y)
			if abs(dx) > 11 || abs(dy) > 11 {continue}
			d := dx * dx + dy * dy
			if d < best {best = d; m.selected = i}
		}
		m.pan = m.selected < 0
	case .MOUSE_MOTION:
		if m.pan {m.center -= [2]f64{f64(e.motion.xrel), -f64(e.motion.yrel)} / scale}
	case .MOUSE_BUTTON_UP, .WINDOW_FOCUS_LOST:
		m.pan = false
	case .KEY_DOWN:
		if e.key.scancode == .TAB && len(m.points) > 0 {
			m.selected = (m.selected + 1) % len(m.points)
			p := m.points[m.selected].position
			m.center = {p[0], p[2]}
		}
	}
}

map_smoke :: proc(view: ^Preview, r: ^sdl.Renderer) -> bool {
	m := &view.scene
	if len(m.points) == 0 {return false}
	ev: sdl.Event
	ev.type = .KEY_DOWN
	ev.key.scancode = .TAB
	map_event(m, r, &ev)
	if m.selected != 0 {return false}
	ev = {}
	ev.type = .MOUSE_WHEEL
	ev.wheel.y = 1
	map_event(m, r, &ev)
	if m.zoom <= 1 {return false}
	ev = {}
	ev.type = .MOUSE_BUTTON_DOWN
	ev.button.button = sdl.BUTTON_LEFT
	ev.button.clicks = 2
	map_event(m, r, &ev)
	return m.zoom == 1 && m.center == m.origin
}
