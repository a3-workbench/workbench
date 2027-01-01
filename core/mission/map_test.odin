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
	testing.expect_value(t, entities[0], Entity{0, "Object", "Example_Scout", {100, -1.25, 499}})
	testing.expect_value(t, entities[1], Entity{2, "Waypoint", "", {2, 0, 1}})
	testing.expect_value(t, entities[2], Entity{-1, "Marker", "route", {3, 4, 5}})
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
	testing.expect_value(t, entities[0], Entity{42, "Waypoint", "", {-9, 15, 60}})
	testing.expect_value(t, entities[1], Entity{43, "Waypoint", "", {10, 1, 30}})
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
