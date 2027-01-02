// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "../../core/scene"
import sdl "vendor:sdl3"

Sync_State :: struct {
	rows:             [dynamic]mission.Link,
	readable, edited: bool,
}

toggle_sync :: proc(v: ^Preview, a, b: int) {
	m := &v.scene
	if min(a, b) < 0 || max(a, b) >= len(m.points) || a == b || m.dragging {
		v.status = "Select two entities to synchronize."
		return
	}
	if !m.links.readable {v.status = "Cannot safely edit connections in this mission."; return}
	for index in ([2]int{a, b}) {
		p := m.points[index]
		if p.id < 0 ||
		   (p.kind != "Object" &&
				   p.kind != "Logic" &&
				   p.kind != "Trigger" &&
				   p.kind != "Waypoint") {
			v.status = "Choose objects, modules, triggers or waypoints with Eden IDs."
			return
		}
	}
	left, right := m.points[a].id, m.points[b].id
	m.edit_revision += 1
	m.links.edited = true
	for row, i in m.links.rows {
		if row.sync && ((row.a == left && row.b == right) || (row.a == right && row.b == left)) {
			ordered_remove(&m.links.rows, i)
			v.status = "Synchronization removed."
			return
		}
	}
	append(&m.links.rows, mission.Link{-1, left, right, true})
	v.status = "Synchronized. Select either endpoint to see links on the map."
}

// Undoing a placement temporarily hides its staged links. Redo restores
// the same entity IDs, so the links automatically become active again.
export_sync :: proc(m: ^Mission_Map, source: string) -> (string, bool) {
	ids: map[int]bool
	defer delete(ids)
	for p in m.points {ids[p.id] = true}
	rows: [dynamic]mission.Link
	defer delete(rows)
	for row in m.links.rows {
		if row.id >= 0 || (ids[row.a] && ids[row.b]) {append(&rows, row)}
	}
	return scene.with_connections(source, rows[:])
}

draw_sync :: proc(r: ^sdl.Renderer, m: ^Mission_Map, a: Region, scale: f64) {
	if m.selected < 0 || m.selected >= len(m.points) || len(m.links.rows) == 0 {return}
	p := m.points[m.selected]
	targets := make(map[int]bool, context.temp_allocator)
	for row in m.links.rows {
		if !row.sync {continue}
		if row.a == p.id {targets[row.b] = true}
		if row.b == p.id {targets[row.a] = true}
	}
	if len(targets) == 0 {return}
	x, y := project(p, m.center, scale, a.w, a.h)
	dialog_color(r, Accent)
	for q in m.points {
		if !targets[q.id] {continue}
		u, v := project(q, m.center, scale, a.w, a.h)
		sdl.RenderLine(r, f32(a.x + x), f32(a.y + y), f32(a.x + u), f32(a.y + v))
	}
}
