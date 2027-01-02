// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/history"

begin_formation_drag :: proc(m: ^Mission_Map) {
	clear(&m.followers)
	for i in m.companions {
		p := m.points[i]
		append(&m.followers, history.Transform{i, p, p})
	}
}

follow_drag :: proc(m: ^Mission_Map) {
	if !m.dragging {return}
	offset := m.points[m.selected].position - m.start
	for &edit in m.followers {
		edit.after.position = edit.before.position + offset
		m.points[edit.index] = edit.after
	}
}

end_formation_drag :: proc(m: ^Mission_Map) {
	for edit in m.followers {m.points[edit.index] = edit.before}
	clear(&m.followers)
}

commit_translation :: proc(m: ^Mission_Map, start: [3]f64) {
	active := &m.points[m.selected]
	if active.position == start {return}
	if len(m.companions) == 0 {
		history.remember(&m.history, {m.selected, start, active.position})
		return
	}
	delta := active.position - start
	old := active^
	old.position = start
	edits := make([dynamic]history.Transform, 0, len(m.companions) + 1)
	defer delete(edits)
	append(&edits, history.Transform{m.selected, old, active^})
	for i in m.companions {
		p := m.points[i]
		next := p
		next.position += delta
		if abs(next.position.x) > 1e8 ||
		   abs(next.position.z) > 1e8 {active.position = start; return}
		append(&edits, history.Transform{i, p, next})
	}
	history.remember_batch(&m.history, edits[:])
	for edit in edits {m.points[edit.index] = edit.after}
}
