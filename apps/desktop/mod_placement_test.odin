// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/mission"
import "../../core/scene"
import "core:strings"
import "core:testing"

@(test)
placed_mod_survives_unmount :: proc(t: ^testing.T) {
	old := scenery.data.archive.placeable
	scenery.data.archive.placeable = nil
	defer scenery.data.archive.placeable = old
	defer {desk.placing = 0; desk.move = false; reveal_selection = false}
	v: Preview
	defer destroy_preview(&v)
	source := mission.new_document()
	data := make([]u8, len(source))
	copy(data, source)
	if !open_data(&v, "Demo.Altis/mission.sqm", data) {testing.expect(t, false); return}
	append(
		&scenery.data.archive.placeable,
		library.Placeable{strings.clone("Demo_Infantry"), "Infantry", "Independent"},
	)
	v.scene.next_id = 0
	prop_command(&v, .Choose_Prop, len(catalogue))
	testing.expect(t, prop_at(desk.placing - 1).icon_id == .Character)
	placed := place_at(&v, {12, 45, 67})
	delete(scenery.data.archive.placeable[0].class)
	delete(scenery.data.archive.placeable)
	scenery.data.archive.placeable = nil
	if !placed {testing.expect(t, false); return}
	encoded, ok := encode_placements(&v.scene)
	defer delete(encoded)
	testing.expect(t, ok && strings.contains(encoded, "side=\"Independent\""))
	points, status := scene.read(encoded)
	defer delete(points)
	testing.expect(
		t,
		status == .None && len(points) == 1 && points[0].object_type == "Demo_Infantry",
	)
}
