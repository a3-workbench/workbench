// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"
import "../../core/input"
import "../../core/scene"
import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

map_save :: proc(view: ^Preview) {
	m := &view.scene
	if !map_dirty(m^) {view.status = "No changes to export."; return}
	current, ok := input.read(view.path, 32 << 20)
	defer delete(current)
	baseline := m.baseline if m.baseline != nil else m.data
	if !ok || string(current) != string(baseline) {
		view.status = "Source changed or unavailable. Check the original before exporting."
		return
	}
	encoded, ready := encode_map(m)
	if !ready {view.status = "Could not verify mission edits. No file written."; return}
	defer delete(encoded)
	stem := view.path[:len(view.path) - 4]
	for n in 1 ..= 999 {
		path := fmt.tprintf("%s-edit-%d.sqm", stem, n)
		if os.exists(path) {continue}
		err := scene.write_copy(path, encoded)
		if err == .Exists {continue}
		if err !=
		   .None {view.status = "Export failed. Check permissions and mission data."; return}
		delete(view.exported)
		view.exported = fmt.aprintf("Saved %s", os.base(path))
		view.status = view.exported
		m.history.saved = m.history.cursor
		m.env.saved = m.env.current
		m.chapter_dirty = false
		m.saved_revision = m.edit_revision
		waypoint_saved()
		return
	}
	view.status = "No free export name beside the mission."
}

map_finish :: proc(m: ^Mission_Map, cancel: bool = false) {
	m.pan = false
	if !m.dragging {return}
	m.dragging = false
	m.from_camera = false
	p := &m.points[m.selected]
	if cancel {p.position = m.start; return}
	history.remember(&m.history, {m.selected, m.start, p.position})
	refresh_bounds(m)
}

map_action :: proc(view: ^Preview, index: int) {
	m := &view.scene
	if m.dragging {return}
	switch index {
	case 0, 1:
		selected := history.step(&m.history, &m.points, index == 1)
		if selected >= -1 {m.selected = selected; refresh_bounds(m)}
	case 2:
		m.zoom = 1; m.center = m.origin
	case 3:
		map_save(view)
	}
}

map_key :: proc(view: ^Preview, key: sdl.KeyboardEvent) {
	m := &view.scene
	if key.scancode == .ESCAPE {map_finish(m, true); return}
	if m.dragging {return}
	if key.mod & sdl.KMOD_CTRL != {} {
		#partial switch key.scancode {
		case .Z:
			map_action(view, 0)
		case .Y:
			map_action(view, 1)
		case .S:
			if !key.repeat {map_save(view)}
		}
		return
	}
	if key.scancode == .TAB && len(m.points) > 0 {
		m.selected = (m.selected + 1) % len(m.points)
		p := m.points[m.selected].position
		m.center = {p[0], p[2]}
		return
	}
	if m.selected < 0 {return}
	step := f64(10) if key.mod & sdl.KMOD_SHIFT != {} else f64(1)
	p := &m.points[m.selected]
	before := p.position
	#partial switch key.scancode {
	case .LEFT:
		p.position.x -= step
	case .RIGHT:
		p.position.x += step
	case .UP:
		p.position.z += step
	case .DOWN:
		p.position.z -= step
	case:
		return
	}
	if abs(p.position.x) > 1e8 || abs(p.position.z) > 1e8 {p.position = before; return}
	history.remember(&m.history, {m.selected, before, p.position})
	refresh_bounds(m)
}

map_dirty :: proc(m: Mission_Map) -> bool {
	return(
		m.edit_revision != m.saved_revision ||
		waypoint_dirty() ||
		m.chapter_dirty ||
		m.env.current != m.env.saved ||
		history.dirty(m.history) ||
		(m.dragging && m.points[m.selected].position != m.start) \
	)
}
