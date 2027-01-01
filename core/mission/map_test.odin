// SPDX-License-Identifier: MPL-2.0
package mission

import "core:testing"

@(test)
map_nested_items :: proc(t: ^testing.T) {
	source :: `class Mission {
        class Entities {
            class Item0 {
                id=1;
                dataType="Group";
                class Entities {
                    class Item0 {
                        class PositionInfo {
                            angles[]={0,1,0};
                            position[]={1e2, -1.25, /* north */ 499};
                        };
                        class Attributes {type="ignore"; position[]={0,0,0};};
                        dataType="Object";
                        id=0;
                        type="Example_Scout";
                    };
                    class Item1 {id=2; dataType="Waypoint"; position[]={2,0,1};};
                };
            };
            class Item1 {dataType="Marker"; type="route"; position[]={3,4,5};};
        };
        class Attributes {class PositionInfo {position[]={6,7,8};};};
    };`
	entities, err := map_entities(source)
	defer delete(entities)
	testing.expect_value(t, err, .None)
	testing.expect_value(t, len(entities), 3)
	if len(entities) != 3 {return}
	testing.expect_value(
		t,
		entities[0],
		Entity {
			id = 0,
			kind = "Object",
			object_type = "Example_Scout",
			position = {100, -1.25, 499},
			angles = {0, 1, 0},
		},
	)
	testing.expect_value(
		t,
		entities[1],
		Entity{id = 2, kind = "Waypoint", object_type = "", position = {2, 0, 1}},
	)
	testing.expect_value(
		t,
		entities[2],
		Entity{id = -1, kind = "Marker", object_type = "route", position = {3, 4, 5}},
	)
	// The read-only view permits missing IDs, but editing must still fail.
	testing.expect_value(t, validate(source), .Syntax)
}

@(test)
map_updated_waypoint :: proc(t: ^testing.T) {
	text, err := move_waypoint(SAMPLE, 42, {-9, 15, 60})
	testing.expect_value(t, err, .None)
	if err != .None {return}
	defer delete(text)
	entities, map_err := map_entities(text)
	defer delete(entities)
	testing.expect_value(t, map_err, .None)
	testing.expect_value(t, len(entities), 2)
	if len(entities) != 2 {return}
	testing.expect_value(
		t,
		entities[0],
		Entity{id = 42, kind = "Waypoint", object_type = "", position = {-9, 15, 60}},
	)
	testing.expect_value(
		t,
		entities[1],
		Entity{id = 43, kind = "Waypoint", object_type = "", position = {10, 1, 30}},
	)
}

@(test)
map_errors_are_atomic :: proc(t: ^testing.T) {
	start :: `class Mission { class Entities {
        class Item0 {dataType="Waypoint"; id=1; position[]={1,2,3};};
        class Item1 {dataType="Object";`
	end :: `};};};`
	bad := []string {
		start + "id=1;" + end,
		start + "class PositionInfo {position[]={1,2};};" + end,
		start + "class PositionInfo {position[]={1,2,3};};position[]={4,5,6};" + end,
		start + "class PositionInfo {position[]={1,2,1e100};};" + end,
		SAMPLE + "/*",
		"\x00raP",
	}
	for source in bad {
		items, err := map_entities(source)
		testing.expect(t, err != .None && items == nil)
	}
}

@(test)
display_attributes :: proc(t: ^testing.T) {
	source :: `class Mission {class Entities {
		class Item0 {dataType="Trigger";position[]={1,2,3};
			class Attributes {name="gate";description="test";sizeA=25;sizeB=12.5;isRectangle=1;};
			angle=89.5;
		};
		class Item1 {dataType="Object";position[]={4,5,6};
			class Attributes {description="pilot";isPlayable=1;isPlayer=1;};
		};
		class Item2 {dataType="Marker";position[]={0,0,0};text="west";a=5;b=8;markerType="RECTANGLE";};
		class Item3 {dataType="Object";position[]={1,1,1};player="PLAY CDG";};
	};};`
	items, err := map_entities(source)
	defer delete(items)
	testing.expect(t, err == .None && len(items) == 4)
	if len(items) != 4 {return}
	a := items[0]
	testing.expect(
		t,
		a.label == "gate" &&
		a.radius_a == 25 &&
		a.radius_b == 12.5 &&
		a.rectangular &&
		a.angle == 89.5,
	)
	testing.expect(t, items[1].label == "pilot" && items[1].player == "PLAYER COMMANDER")
	b := items[2]
	testing.expect(t, b.label == "west" && b.radius_a == 5 && b.radius_b == 8 && b.rectangular)
	testing.expect(t, items[3].player == "PLAY CDG")
}
