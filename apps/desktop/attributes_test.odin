// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "../../core/scene"
import "core:testing"

@(test)
attribute_search_and_apply :: proc(t: ^testing.T) {
	source :: `version=54;class Mission {class Entities {items=1;class Item0 {
		dataType="Object";type="Example";id=5;position[]={1,2,3};class Attributes {};
	};};};`
	fields, ok := scene.attributes(source, 5)
	testing.expect(t, ok)
	if !ok {return}
	defer mission.destroy_attributes(fields)
	data := make([]u8, len(source))
	copy(data, source)
	a := Attribute_Panel {
		source    = string(data),
		id        = 5,
		fields    = fields,
		searching = true,
	}
	defer delete(a.source)
	defer delete(a.search.data)
	defer delete(a.editor.data)
	defer delete(a.results)
	attribute_edit(&a, "init")
	testing.expect(t, len(a.results) == 1)
	a.searching = false
	attribute_edit(&a, "one\nβ")
	attribute_key(nil, &a, {scancode = .BACKSPACE}, 4)
	testing.expect(t, string(a.editor.data[:]) == "one\n")
	attribute_edit(&a, "two")
	v: Preview
	defer {
		for change in v.scene.edits {delete(change.path); delete(change.value)}
		delete(v.scene.edits)
	}
	testing.expect(t, apply_attribute(&v, &a) && !attribute_modified(&a))
	testing.expect(t, len(v.scene.edits) == 1 && v.scene.edits[0].value == "one\ntwo")
	a.searching = true
	a.search.mark = 0
	attribute_edit(&a, "health")
	a.searching = false
	attribute_edit(&a, "2")
	testing.expect(t, !apply_attribute(&v, &a) && len(v.scene.edits) == 1)
}
