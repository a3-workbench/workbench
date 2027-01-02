// SPDX-License-Identifier: MPL-2.0
package rap

import "core:strings"
import "core:testing"

PROP_NESTED ::
	"\x00raP\x00\x00\x00\x00\x08\x00\x00\x00r\x01\x00\x00\x00\x03\x01\x02vers" +
	"ion\x006\x00\x00\x00\x00Mission\x00A\x00\x00\x00\x00Ed" +
	"itorData\x00\x1c\x01\x00\x00r\x01\x00\x00\x00\x02\x00Enti" +
	"ties\x00`\x00\x00\x00\x00Intel\x00\x05\x01\x00\x00\x1c\x01\x00\x00" +
	"\x00\x02\x01\x02items\x00\x01\x00\x00\x00\x00Item0\x00}\x00\x00" +
	"\x00\x05\x01\x00\x00\x00\x03\x01\x00dataType\x00Group\x00" +
	"\x01\x02id\x00\x07\x00\x00\x00\x00Entities\x00\xab\x00\x00\x00\x05" +
	"\x01\x00\x00\x00\x02\x01\x02items\x00\x01\x00\x00\x00\x00Item0\x00" +
	"\xc8\x00\x00\x00\x05\x01\x00\x00\x00\x03\x01\x00dataType\x00Way" +
	"point\x00\x01\x02id\x00\x05\x00\x00\x00\x02position" +
	"\x00\x03\x02\x00\x00\x00\x00\x02\xfe\xff\xff\xff\x02\x1f\x00\x00\x00\x05\x01\x00\x00\x00\x01\x01" +
	"\x00note\x00untouched\x00\x1c\x01\x00\x00\x00\x02\x00I" +
	"temIDProvider\x00L\x01\x00\x00\x00Marke" +
	"rIDProvider\x00_\x01\x00\x00r\x01\x00\x00\x00\x01\x01\x02" +
	"nextID\x00\x02\x00\x00\x00_\x01\x00\x00\x00\x01\x01\x02nextI" +
	"D\x00c\x00\x00\x00r\x01\x00\x00\x00\x00\x00\x00"

PROP_EMPTY ::
	"\x00raP\x00\x00\x00\x00\x08\x00\x00\x00\xbd\x00\x00\x00\x00\x03\x01\x02vers" +
	"ion\x006\x00\x00\x00\x00EditorData\x00A\x00\x00\x00" +
	"\x00Mission\x00\x97\x00\x00\x00\xbd\x00\x00\x00\x00\x02\x00Item" +
	"IDProvider\x00q\x00\x00\x00\x00MarkerID" +
	"Provider\x00\x84\x00\x00\x00\x97\x00\x00\x00\x00\x01\x01\x02nex" +
	"tID\x00\x02\x00\x00\x00\x84\x00\x00\x00\x00\x01\x01\x02nextID\x00c" +
	"\x00\x00\x00\x97\x00\x00\x00\x00\x01\x00Entities\x00\xab\x00\x00\x00\xbd" +
	"\x00\x00\x00\x00\x01\x01\x02items\x00\x00\x00\x00\x00\xbd\x00\x00\x00\x00\x00\x00" +
	"\x00"

@(test)
add_after_group :: proc(t: ^testing.T) {
	// The unpositioned group's ID exceeds both the waypoint and provider.
	id, err := next_id(PROP_NESTED)
	testing.expect(t, err == .None && id == 8)
	prop := Entity {
		id          = id,
		kind        = "Object",
		object_type = "Example_Box",
		position    = {-1.5, 42, 321},
	}
	output, status := append_props(PROP_NESTED, {prop})
	testing.expect_value(t, status, .None)
	if status != .None {return}
	defer delete(output)
	next, check := next_id(output)
	testing.expect(t, check == .None && next == 9)
	entities, read := map_entities(output)
	defer delete(entities)
	testing.expect(t, read == .None && len(entities) == 2)
	if len(entities) != 2 {return}
	testing.expect_value(
		t,
		entities[0],
		Entity{id = 5, kind = "Waypoint", object_type = "", position = {0, -2, 31}},
	)
	testing.expect_value(t, entities[1], prop)
	testing.expect(t, strings.contains(output, "note\x00untouched\x00"))
	testing.expect(t, strings.contains(output, "nextID\x00\x63\x00\x00\x00"))
	testing.expect(t, strings.contains(output, "side\x00Empty\x00"))
}

@(test)
add_many_props :: proc(t: ^testing.T) {
	id, err := next_id(PROP_EMPTY)
	testing.expect(t, err == .None && id == 2)
	props: [127]Entity
	for &prop, i in props {prop = Entity {
			id          = id + i,
			kind        = "Object",
			object_type = "Box_1",
			position    = {1, 2, f64(i)},
		}}
	// The new Entities class now requires two bytes to encode its entry count.
	output, status := append_props(PROP_EMPTY, props[:])
	testing.expect_value(t, status, .None)
	if status != .None {return}
	defer delete(output)
	items, check := map_entities(output)
	defer delete(items)
	testing.expect(t, check == .None && len(items) == len(props))
	if len(items) != len(props) {return}
	for item, i in items {testing.expect_value(t, item, props[i])}
	again, e := append_props(
		output,
		{{id = 150, kind = "Object", object_type = "Final_Box", position = {1, 2, 3}}},
	)
	defer delete(again)
	testing.expect_value(t, e, .None)
	next, result := next_id(again)
	testing.expect(t, result == .None && next == 151)
}

@(test)
reject_prop_conflicts :: proc(t: ^testing.T) {
	box := Entity {
		id          = 8,
		kind        = "Object",
		object_type = "Box",
		position    = {1, 2, 3},
	}
	for prop in ([]Entity{{id = 7, kind = "Object", object_type = "Box", position = {}}, {id = 8, kind = "Object", object_type = "Other", position = {}}, {id = 9, kind = "Object", object_type = "Bad;Class", position = {}}, {id = 9, kind = "Group", object_type = "Box", position = {}}, {id = 9, kind = "Object", object_type = "Box", position = {1e100, 0, 0}}, {id = MAX_ID, kind = "Object", object_type = "Box", position = {}}}) {
		out, err := append_props(PROP_NESTED, {box, prop})
		testing.expect(t, err != .None && out == "")
	}
	data := make([]u8, len(PROP_NESTED))
	defer delete(data)
	for at in ([]int{strings.index(PROP_NESTED, "id\x00\x05") + 3, strings.index(PROP_NESTED, "items\x00") + 6}) {
		copy(data, PROP_NESTED)
		data[at] = 7
		_, err := next_id(string(data))
		testing.expect_value(t, err, .Malformed)
	}
	_, missing := next_id(SAMPLE)
	testing.expect(t, missing != .None)
}

@(test)
unit_group_placement :: proc(t: ^testing.T) {
	props := []Entity {
		{id = 2, kind = "Object", object_type = "B_Soldier_F", position = {5, 23.5, 12}},
		{id = 3, kind = "Object", object_type = "O_Soldier_F", position = {12, 14, 42}},
		{id = 4, kind = "Object", object_type = "I_Soldier_F", position = {52, 3, 11}},
	}
	result, err := append_props(PROP_EMPTY, props)
	testing.expect_value(t, err, .None)
	if err != .None {return}
	defer delete(result)
	for side in ([]string{"West", "East", "Independent"}) {testing.expect(t, strings.contains(result, side))}
	id, ok := next_id(result)
	testing.expect(t, ok == .None && id == 8)
	points, reason := map_entities(result)
	defer delete(points)
	testing.expect(t, reason == .None && len(points) == 3)
	for p, i in points {testing.expect(t, p.id == props[i].id && p.position == props[i].position)}
}

@(test)
append_mod_units :: proc(t: ^testing.T) {
	props := []Entity {
		{id = 2, kind = "Object", object_type = "Addon_Rifleman", unit_side = "Independent"},
		{id = 3, kind = "Object", object_type = "Addon_Medic", unit_side = "Civilian"},
		{id = 4, kind = "Object", object_type = "Addon_Car"},
	}
	out, err := append_props(PROP_EMPTY, props)
	testing.expect_value(t, err, .None)
	if err != .None {return}
	defer delete(out)
	testing.expect(
		t,
		strings.count(out, "side\x00Independent\x00") == 2 &&
		strings.count(out, "side\x00Civilian\x00") == 2,
	)
	testing.expect(t, strings.count(out, "side\x00Empty\x00") == 1)
	nodes, valid := binary_routes(out)
	defer delete(nodes)
	testing.expect(
		t,
		valid &&
		len(nodes) == 5 &&
		nodes[1].parent == 0 &&
		nodes[3].parent == 2 &&
		nodes[4].parent < 0,
	)
	id, status := next_id(out)
	testing.expect(t, status == .None && id == 7)
	for invalid in ([]string{"civilian", "Empty", "West\x00East", "East\";id=8;"}) {
		props[0].unit_side = invalid
		result, bad := append_props(PROP_EMPTY, props)
		testing.expect(t, bad == .Malformed && result == "")
	}
	props[0] = {
		id          = 2,
		kind        = "Trigger",
		object_type = "EmptyDetectorAreaR50",
		unit_side   = "West",
	}
	result, bad := append_props(PROP_EMPTY, props)
	testing.expect(t, bad == .Malformed && result == "")
}
