// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/scene"
import "core:strings"

Attribute_Edit :: struct {
	id:          int,
	path, value: string,
}

destroy_attribute_edits :: proc(m: ^Mission_Map) {
	close_attributes()
	for change in m.edits {delete(change.path); delete(change.value)}
	delete(m.edits)
}

record_attribute :: proc(m: ^Mission_Map, id: int, path, value: string) {
	for &change in m.edits {
		if change.id != id || change.path != path {continue}
		if change.value == value {return}
		next := strings.clone(value)
		delete(change.value)
		change.value = next
		m.edit_revision += 1
		return
	}
	append(&m.edits, Attribute_Edit{id, strings.clone(path), strings.clone(value)})
	m.edit_revision += 1
}

// Keep pending fields outside the parsed entities. An undone placement can
// return on redo, so skip its fields until the ID is present again.
active_map :: proc(m: ^Mission_Map) -> (string, bool) {
	out, ok := encode_placements(m)
	if !ok {return out, false}
	if len(m.edits) == 0 {return export_rotations(m, out)}
	present: map[int]bool
	defer delete(present)
	for p in m.points {present[p.id] = true}
	for edit in m.edits {
		if !present[edit.id] {continue}
		next, valid := scene.set_attribute(out, edit.id, edit.path, edit.value)
		delete(out)
		if !valid {return "", false}
		out = next
	}
	return export_rotations(m, out)
}
