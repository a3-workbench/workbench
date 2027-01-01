// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "../../core/scene"
import "core:strings"
import sdl "vendor:sdl3"

Attribute_Panel :: struct {
	source:                  string,
	id:                      int,
	fields:                  []mission.Attribute,
	results:                 [dynamic]int,
	row, scroll, first_line: int,
	searching, dragging:     bool,
	search, editor:          Attribute_Input,
	message:                 string,
}

attribute_panel: Attribute_Panel

attributes_open :: proc() -> bool {return attribute_panel.source != ""}

close_attributes :: proc() {
	if !attributes_open() {return}
	if desk.window != nil {_ = sdl.StopTextInput(desk.window)}
	a := &attribute_panel
	delete(a.source)
	mission.destroy_attributes(a.fields)
	delete(a.results)
	delete(a.search.data)
	delete(a.editor.data)
	a^ = {}
}

open_attributes :: proc(v: ^Preview) {
	m := &v.scene
	if m.selected < 0 ||
	   m.selected >= len(m.points) {v.status = "Select an entity to edit."; return}
	id := m.points[m.selected].id
	source, ok := active_map(m)
	if !ok {v.status = "Cannot prepare the selected mission."; return}
	fields, valid := scene.attributes(source, id)
	if !valid || len(fields) == 0 {
		mission.destroy_attributes(fields)
		delete(source)
		v.status = "No editable attributes for this entity."
		return
	}
	close_attributes()
	stop_input()
	desk.action = .None
	attribute_panel = {
		source    = source,
		id        = id,
		fields    = fields,
		searching = true,
	}
	filter_attributes(&attribute_panel)
	if desk.window != nil {_ = sdl.StartTextInput(desk.window)}
}

attribute_choice :: proc(a: ^Attribute_Panel) -> ^mission.Attribute {
	if a.row < 0 || a.row >= len(a.results) {return nil}
	return &a.fields[a.results[a.row]]
}

attribute_modified :: proc(a: ^Attribute_Panel) -> bool {
	field := attribute_choice(a)
	return field != nil && field.value != string(a.editor.data[:])
}

attribute_select :: proc(a: ^Attribute_Panel, index: int) {
	a.row = clamp(index, 0, max(0, len(a.results) - 1))
	a.message = ""
	clear(&a.editor.data)
	if field := attribute_choice(a); field != nil {
		append(&a.editor.data, ..transmute([]u8)field.value)
	}
	a.editor.caret = len(a.editor.data)
	a.editor.mark = 0
	a.first_line = 0
}

filter_attributes :: proc(a: ^Attribute_Panel) {
	clear(&a.results)
	query := string(a.search.data[:])
	for field, i in a.fields {
		if matches(field.path, query) || matches(field.value, query) {append(&a.results, i)}
	}
	a.scroll = 0
	attribute_select(a, 0)
}

// Commit only after a full round trip through the active document's codec.
// Keep the last accepted snapshot to validate further changes in the panel.
apply_attribute :: proc(v: ^Preview, a: ^Attribute_Panel) -> bool {
	if !attribute_modified(a) {return true}
	field := attribute_choice(a)
	value := string(a.editor.data[:])
	output, ok := scene.set_attribute(a.source, a.id, field.path, value)
	if !ok {
		a.message =
			"Check the value and its allowed range." if field.numeric else "Could not save this field."
		return false
	}
	record_attribute(&v.scene, a.id, field.path, value)
	delete(a.source)
	a.source = output
	delete(field.value)
	field.value = strings.clone(value)
	a.editor.mark = a.editor.caret
	a.message = "Applied"
	return true
}

attribute_browse :: proc(a: ^Attribute_Panel, index, rows: int) {
	if attribute_modified(a) {a.message = "Apply or discard this edit first."; return}
	attribute_select(a, index)
	a.scroll = clamp(a.scroll, max(0, a.row - rows + 1), a.row)
}
