// SPDX-License-Identifier: MPL-2.0
package mission

import "core:testing"

@(test)
position_source_order :: proc(t: ^testing.T) {
	// Both entries lack IDs. The parent position precedes the child in the
	// file, while the child appears first in the map.
	prefix ::
		"\xef\xbb\xbfclass Mission {\r\n" +
		`class Entities {
        class Item0 {
            dataType="Object"; class PositionInfo {position[]={`
	middle :: `, /* altitude */ 2.00,3e1};};
            class Attributes {position[]={0,0,0};};
            class Entities { class Item0 {
                dataType="Marker";
                position[]={0,9.0,`
	suffix :: `};
            };};
        };
    };};`
	original :: prefix + "1" + middle + "3000" + suffix
	expected :: prefix + "-12.5" + middle + "2" + suffix
	positions := [][3]f64{{0, 9, 2}, {-12.5, 2, 30}}
	result, err := with_positions(original, positions)
	testing.expect_value(t, err, .None)
	if err != .None {return}
	defer delete(result)
	testing.expect_value(t, result, expected)
}

@(test)
position_noop_and_empty :: proc(t: ^testing.T) {
	result, err := with_positions(SAMPLE, [][3]f64{{10, 1, 30}, {10, 1, 30}})
	testing.expect_value(t, err, .None)
	if err != .None {return}
	defer delete(result)
	testing.expect_value(t, result, SAMPLE)
	empty :: "class Mission {};"
	text, empty_err := with_positions(empty, nil)
	testing.expect_value(t, empty_err, .None)
	if empty_err != .None {return}
	defer delete(text)
	testing.expect_value(t, text, empty)
}

@(test)
reject_position_edits :: proc(t: ^testing.T) {
	nan := transmute(f64)u64(0x7ff8000000000000)
	inf := transmute(f64)u64(0x7ff0000000000000)
	bad := [][][3]f64 {
		{{1, 2, 3}},
		{{1, 2, 3}, {4, 5, 6}, {7, 8, 9}},
		{{1, 2, 3}, {4, nan, 6}},
		{{1, 2, 3}, {4, 5, inf}},
		{{1, 2, 3}, {-1e100, 5, 6}},
	}
	for values in bad {
		text, err := with_positions(SAMPLE, values)
		testing.expect_value(t, err, .Invalid_Position)
		testing.expect_value(t, text, "")
	}
	text, err := with_positions(SAMPLE + "}", [][3]f64{{1, 2, 3}, {4, 5, 6}})
	testing.expect_value(t, err, .Syntax)
	testing.expect_value(t, text, "")
}
