// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strings"
import "core:testing"

@(test)
static_props_from_empty :: proc(t: ^testing.T) {
	source := new_document()
	first, err := next_id(source)
	testing.expect_value(t, err, .None)
	testing.expect_value(t, first, 0)
	props := []Entity {
		{id = 0, kind = "Object", object_type = "Example_Crate", position = {1.25, 0, -2}},
		{id = 8, kind = "Object", object_type = "Test_Barrel", position = {5, -3.125, 7}},
	}
	result, status := append_props(source, props)
	testing.expect_value(t, status, .None)
	if status != .None {return}
	defer delete(result)
	testing.expect(t, strings.contains(result, "items=2;"))
	testing.expect(t, strings.contains(result, "nextID=9;"))
	testing.expect(t, strings.contains(result, `side="Empty";`))
	testing.expect(t, strings.contains(result, "class Attributes {};"))
	testing.expect_value(t, validate(result), .None)
	entities, read_err := map_entities(result)
	defer delete(entities)
	testing.expect_value(t, read_err, .None)
	testing.expect_value(t, len(entities), 2)
	if len(entities) == 2 {
		for prop, i in props {testing.expect_value(t, entities[i], prop)}
	}
	copy, status2 := append_props(result, nil)
	testing.expect_value(t, status2, .None)
	if status2 == .None {
		defer delete(copy)
		testing.expect_value(t, copy, result)
	}
}

@(test)
preserve_nested_metadata :: proc(t: ^testing.T) {
	nested :: `class Item0 {
        dataType="Group"; id=92;
        class Entities {
            items=1;
            class Item0 {dataType="Object"; id=8;
                class PositionInfo { position[]={-2, /* keep */ 1.00,8}; };
            };
        };
    };`
	source ::
		"\xEF\xBB\xBFversion=54;\r\n" +
		"class Mission { class Entities {items= /* top */ 1;" +
		nested +
		"};};\r\n" +
		"class EditorData {class MarkerIDProvider {nextID=2;};" +
		"class ItemIDProvider {nextID=10;};};"
	first, err := next_id(source)
	testing.expect_value(t, err, .None)
	testing.expect_value(t, first, 93)
	result, status := append_props(
		source,
		[]Entity{{id = first, kind = "Object", object_type = "Test_1", position = {1, 2, 3}}},
	)
	testing.expect_value(t, status, .None)
	if status != .None {return}
	defer delete(result)
	testing.expect(t, strings.contains(result, nested + "\r\n        class Item1\r\n"))
	testing.expect(t, strings.contains(result, "items= /* top */ 2;"))
	testing.expect(
		t,
		strings.has_suffix(
			result,
			"class MarkerIDProvider {nextID=2;};class ItemIDProvider {nextID=94;};};",
		),
	)
	testing.expect(t, strings.has_prefix(result, "\xEF\xBB\xBFversion=54;\r\n"))
}

@(test)
reject_ambiguous_insertion :: proc(t: ^testing.T) {
	header :: "version=54;class EditorData {class ItemIDProvider {nextID=31;};};"
	mission :: "class Mission {class Entities {items=0;};};"
	empty :: header + mission
	first, status := next_id(empty)
	testing.expect_value(t, status, .None)
	testing.expect_value(t, first, 31)
	sources := []string {
		mission,
		"version=55;" + mission,
		header + "class Mission {class Entities {};};",
		header + "class Mission {class Entities {items=1;};};",
		header + "class Mission {class Entities {items=0;items=0;};};",
		header + "class Mission {class Entities {items=0;};class Entities {items=0;};};",
		header +
		`class Mission {class Entities {items=1; class Item1 {dataType="Group";id=1;};};};`,
		header + `class Mission {class Entities {items=1; class Item0 {dataType="Group";};};};`,
		header +
		`class Mission {class Entities {items=2; class Item0 {dataType="Layer";id=1;}; class Item1 {dataType="Group";id=1;};};};`,
		empty + "class EditorData {};",
		"\x00raP",
	}
	for bad in sources {
		_, err := next_id(bad)
		testing.expect(t, err != .None)
	}
	invalid := [][]Entity {
		{{id = 0, kind = "Object", object_type = "Test_1", position = {}}},
		{{id = 31, kind = "Object", object_type = "bad\";id=10;", position = {}}},
		{{id = 31, kind = "Object", object_type = "", position = {}}},
		{{id = 31, kind = "Marker", object_type = "Test_1", position = {}}},
		{{id = 31, kind = "Object", object_type = "Test_1", position = {1, 1e90, 0}}},
		{
			{id = 31, kind = "Object", object_type = "Test_1", position = {}},
			{id = 31, kind = "Object", object_type = "Test_2", position = {}},
		},
	}
	for props in invalid {
		text, err := append_props(empty, props)
		testing.expect(t, err != .None && text == "")
	}
}

@(test)
unit_group_placement :: proc(t: ^testing.T) {
	props := []Entity {
		{id = 0, kind = "Object", object_type = "B_Soldier_F", position = {5, 23.5, 12}},
		{id = 1, kind = "Object", object_type = "O_Soldier_F", position = {12, 14, 42}},
		{id = 2, kind = "Object", object_type = "I_Soldier_F", position = {52, 3, 11}},
		{id = 3, kind = "Object", object_type = "Land_Box_F", position = {4, 24, 12}},
	}
	result, err := append_props(new_document(), props)
	testing.expect_value(t, err, .None)
	if err != .None {return}
	defer delete(result)
	for side in ([]string{"West", "East", "Independent", "Empty"}) {testing.expect(t, strings.contains(result, side))}
	testing.expect(t, strings.contains(result, "nextID=7;"))
	points, reason := map_entities(result)
	defer delete(points)
	testing.expect(t, reason == .None && len(points) == 4)
	for p, i in points {testing.expect(t, p.id == i && p.position == props[i].position)}
}
