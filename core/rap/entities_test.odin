// SPDX-License-Identifier: MPL-2.0
package rap

import "core:strings"
import "core:testing"

// Synthetic group with an object's nested PositionInfo and a direct waypoint.
// Both positions mix signed integer and floating point coordinates.
MAP_SAMPLE ::
	"\x00raP\x00\x00\x00\x00\x08\x00\x00\x00C\x01\x00\x00\x00\x02\x01\x02vers" +
	"ion\x006\x00\x00\x00\x00Mission\x001\x00\x00\x00C\x01\x00" +
	"\x00\x00\x01\x00Entities\x00E\x00\x00\x00C\x01\x00\x00\x00\x01\x00" +
	"Item0\x00V\x00\x00\x00C\x01\x00\x00\x00\x03\x01\x00dataTy" +
	"pe\x00Group\x00\x01\x02id\x00\x03\x00\x00\x00\x00Entit" +
	"ies\x00\x84\x00\x00\x00C\x01\x00\x00\x00\x02\x00Item0\x00\xa0\x00\x00" +
	"\x00\x00Item1\x00\x06\x01\x00\x00C\x01\x00\x00\x00\x04\x01\x00type" +
	"\x00B_Soldier_F\x00\x01\x02id\x00\x07\x00\x00\x00\x01\x00" +
	"dataType\x00Object\x00\x00Positio" +
	"nInfo\x00\xe6\x00\x00\x00\x06\x01\x00\x00\x00\x01\x02positio" +
	"n\x00\x03\x02\xfd\xff\xff\xff\x01\x00\x00\xc0?\x02*\x00\x00\x00\x06\x01\x00\x00\x00\x03" +
	"\x02position\x00\x03\x02\xfd\xff\xff\xff\x01\x00\x00\xc0?\x02*\x00" +
	"\x00\x00\x01\x00dataType\x00Waypoint\x00\x01\x02" +
	"id\x00\x09\x00\x00\x00C\x01\x00\x00\x00\x00\x00\x00"

@(test)
positioned_items :: proc(t: ^testing.T) {
	items, err := map_entities(MAP_SAMPLE)
	defer delete(items)
	testing.expect_value(t, err, .None)
	testing.expect(t, len(items) == 2)
	if len(items) != 2 {return}
	testing.expect_value(t, items[0], Entity{7, "Object", "B_Soldier_F", {-3, 1.5, 42}})
	testing.expect_value(t, items[1], Entity{9, "Waypoint", "", {-3, 1.5, 42}})
	summary, check := inspect(MAP_SAMPLE)
	testing.expect_value(t, check, .None)
	testing.expect_value(t, summary.entities, 3)
	testing.expect_value(t, summary.waypoints, 1)
}

@(test)
no_position_no_marker :: proc(t: ^testing.T) {
	items, err := map_entities(SAMPLE)
	defer delete(items)
	testing.expect_value(t, err, .None)
	testing.expect(t, len(items) == 0)
}

@(test)
bad_positions_no_partial_results :: proc(t: ^testing.T) {
	data := make([]u8, len(MAP_SAMPLE))
	defer delete(data)
	begin := strings.last_index(MAP_SAMPLE, "position\x00") + 9
	// Invalid arity, unknown number type, infinite elevation, broken class end.
	for offset in ([]int{begin, begin + 1, begin + 10, len(data) - 5}) {
		copy(data, MAP_SAMPLE)
		data[offset] = 255
		items, err := map_entities(string(data))
		testing.expect(t, err != .None)
		testing.expect(t, len(items) == 0)
		delete(items)
	}
}

@(test)
map_truncation :: proc(t: ^testing.T) {
	source := MAP_SAMPLE
	for end in 0 ..< len(source) {
		items, err := map_entities(source[:end])
		testing.expect(t, err != .None)
		testing.expect(t, len(items) == 0)
		delete(items)
	}
}
