// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"
import "core:strings"
import "core:testing"

@(test)
attribute_pointer_growth :: proc(t: ^testing.T) {
	props := [2]Entity {
		{id = 20, kind = "Object", object_type = "Small", position = {0, 1, 2}},
		{id = 21, kind = "Object", object_type = "Other", position = {3, 4, 5}},
	}
	source, err := append_props(PROP_NESTED, props[:])
	defer delete(source)
	testing.expect(t, err == .None)
	a, ok := set_attribute(source, 20, "Attributes/name", "longer_name")
	defer delete(a)
	testing.expect(t, ok)
	b, short := set_attribute(a, 20, "Attributes/name", "x")
	defer delete(b)
	testing.expect(t, short && len(b) < len(a))
	c, added := set_attribute(b, 20, "Attributes/isPlayable", "1")
	defer delete(c)
	testing.expect(t, added)
	fields, read := attributes(c, 20)
	defer mission.destroy_attributes(fields)
	testing.expect(t, read)
	points, status := map_entities(c)
	defer delete(points)
	testing.expect(t, status == .None && len(points) == 3)
	if len(points) == 3 {
		testing.expect(t, points[1].label == "x" && points[1].player == "PLAY CDG")
		testing.expect(t, points[2] == props[1])
	}
	testing.expect(t, strings.contains(c, "note\x00untouched\x00"))
}

@(test)
binary_stance :: proc(t: ^testing.T) {
	props := [1]Entity {
		{id = 20, kind = "Object", object_type = "B_Soldier_F", position = {2, 3, 4}},
	}
	source, err := append_props(PROP_NESTED, props[:])
	defer delete(source)
	testing.expect(t, err == .None)
	first, ok := set_attribute(source, 20, "Attributes/unitPos", "middle")
	defer delete(first)
	second, valid := set_attribute(first, 20, "Attributes/unitPos", "down")
	defer delete(second)
	points, status := map_entities(second)
	defer delete(points)
	testing.expect(t, ok && valid && status == .None && len(points) == 2)
	if len(points) ==
	   2 {testing.expect(t, points[1].stance == .Prone && points[1].position == props[0].position)}
	testing.expect(t, strings.contains(second, "note\x00untouched\x00"))
}

@(test)
insert_rotation :: proc(t: ^testing.T) {
	props := [1]Entity{{id = 20, kind = "Object", object_type = "Small", position = {0, 1, 2}}}
	source, err := append_props(PROP_NESTED, props[:])
	defer delete(source)
	testing.expect(t, err == .None)
	a, ok := set_attribute(source, 20, "PositionInfo/angles[1]", "1.5")
	defer delete(a)
	testing.expect(t, ok)
	b, changed := set_attribute(a, 20, "PositionInfo/angles[1]", "0.5")
	defer delete(b)
	points, status := map_entities(b)
	defer delete(points)
	testing.expect(
		t,
		changed && status == .None && len(points) == 2 && points[1].angles == [3]f64{0, 0.5, 0},
	)
}
