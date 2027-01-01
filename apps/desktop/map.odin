// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "../../core/input"
import "../../core/mission"
import "../../core/scene"
import "core:strings"
import sdl "vendor:sdl3"

Mission_Map :: struct {
	original_count, next_id: int,
	from_camera:             bool,
	hit:                     [3]f64,
	data:                    []u8,
	points:                  [dynamic]mission.Entity,
	center, origin, span:    [2]f64,
	zoom:                    f64,
	selected:                int,
	pan, dragging:           bool,
	start:                   [3]f64,
	anchor:                  [2]f64,
	history:                 history.History,
}

open_map :: proc(view: ^Preview, path: string) -> bool {
	data, ok := input.read(path, 32 << 20)
	if !ok {view.status = "Cannot read mission (32 MiB limit)."; return false}
	points, err := scene.read(string(data))
	if err != .None {delete(data); view.status = "Cannot parse mission."; return false}
	next := Mission_Map {
		data           = data,
		points         = points,
		original_count = len(points),
		next_id        = -1,
		zoom           = 1,
		selected       = -1,
	}
	for p in points {
		if !(abs(p.position.x) <= 1e8 && abs(p.position.z) <= 1e8) {
			delete(points); delete(data); view.status = "Invalid map coordinate."; return false
		}
	}
	map_bounds(&next)
	next.center = next.origin
	name := strings.clone(path)
	destroy_preview(view)
	view^ = Preview {
		scene = next,
		path  = name,
	}
	desk.placing = 0
	desk.scroll = 0
	desk.search = ""
	desk.welcome = false
	desk.satellite = altis(view)
	desk.mode = .Map_View
	desk.camera = {}
	if desk.satellite && len(points) == 0 {
		view.scene.origin = {15360, 15360}
		view.scene.center = view.scene.origin
		view.scene.span = {30720, 30720}
	}
	return true
}

map_bounds :: proc(m: ^Mission_Map) {
	low, high: [2]f64
	for p, i in m.points {
		for v, j in ([2]f64{p.position.x, p.position.z}) {
			if i == 0 || v < low[j] {low[j] = v}
			if i == 0 || v > high[j] {high[j] = v}
		}
	}
	m.span = high - low
	m.origin = (high + low) * 0.5
}

map_scale :: proc(m: ^Mission_Map, w, h: int) -> f64 {
	return(
		min(f64(max(1, w - 90)) / max(50, m.span.x), f64(max(1, h - 146)) / max(50, m.span.y)) *
		m.zoom \
	)
}

project :: proc(p: mission.Entity, center: [2]f64, scale: f64, w, h: int) -> (int, int) {
	return w / 2 + int((p.position.x - center.x) * scale),
		h / 2 - int((p.position.z - center.y) * scale)
}

pick :: proc(m: ^Mission_Map, scale: f64, x, y, w, h: int) -> int {
	best, index := 145, -1
	for p, i in m.points {
		a, b := project(p, m.center, scale, w, h)
		dx, dy := x - a, y - b
		if abs(dx) > 12 || abs(dy) > 12 {continue}
		d := dx * dx + dy * dy
		if d < best || d == best && i == m.selected {best = d; index = i}
	}
	return index
}

map_pointer :: proc(m: ^Mission_Map, e: ^sdl.Event, area: Region) {
	w, h := area.w, area.h
	scale := map_scale(m, w, h)
	x, y := desk.x - area.x, desk.y - area.y
	#partial switch e.type {
	case .MOUSE_WHEEL:
		if m.dragging || !inside(area) {return}
		delta := e.wheel.y
		if e.wheel.direction == .FLIPPED {delta = -delta}
		m.zoom = clamp(m.zoom * (1 + 0.2 * f64(clamp(delta, -3, 3))), 0.001, 4096)
		offset := [2]f64{f64(x - w / 2), f64(h / 2 - y)}
		m.center += offset * (1 / scale - 1 / map_scale(m, w, h))
	case .MOUSE_BUTTON_DOWN:
		if !inside(area) || m.dragging {return}
		if e.button.button == sdl.BUTTON_MIDDLE ||
		   e.button.button == sdl.BUTTON_RIGHT {m.pan = true; return}
		if e.button.button != sdl.BUTTON_LEFT {return}
		m.selected = pick(m, scale, x, y, w, h)
		if e.button.clicks == 2 {
			if m.selected < 0 {m.zoom = 1; m.center = m.origin} else {focus_point(m)}
			return
		}
		if m.selected < 0 {m.pan = true; return}
		desk.scroll = max(0, m.selected - 4)
		if desk.move {
			m.dragging = true
			m.anchor = {f64(x), f64(y)}
			m.start = m.points[m.selected].position
		}
	case .MOUSE_MOTION:
		if m.pan {m.center -= [2]f64{f64(e.motion.xrel), -f64(e.motion.yrel)} / scale}
		if m.dragging {
			dx, dz := f64(x) - m.anchor.x, m.anchor.y - f64(y)
			p := &m.points[m.selected]
			p.position.x = clamp(m.start.x + dx / scale, -1e8, 1e8)
			p.position.z = clamp(m.start.z + dz / scale, -1e8, 1e8)
			if desk.snap && (dx != 0 || dz != 0) {
				p.position.x = f64(int(p.position.x + (0.5 if p.position.x >= 0 else -0.5)))
				p.position.z = f64(int(p.position.z + (0.5 if p.position.z >= 0 else -0.5)))
			}
		}
	case .MOUSE_BUTTON_UP, .WINDOW_FOCUS_LOST:
		map_finish(m)
	}
}

focus_point :: proc(m: ^Mission_Map) {
	if m.selected < 0 {return}
	pos := m.points[m.selected].position
	m.center = {pos.x, pos.z}
	m.zoom = max(m.zoom, min(1024, max(m.span.x, m.span.y) / 500))
}
