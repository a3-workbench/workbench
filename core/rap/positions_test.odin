// SPDX-License-Identifier: MPL-2.0
package rap

import "core:strings"
import "core:testing"

@(test)
position_bytes :: proc(t: ^testing.T) {
	// Change an integer, an existing float, then promote an integer to float.
	edits := [][3]f64{{-2147483648, -2.5, 42}, {-3, 1.5, 11.25}}
	result, err := with_positions(MAP_SAMPLE, edits)
	testing.expect_value(t, err, .None)
	if err != .None {return}
	defer delete(result)
	start := strings.index(MAP_SAMPLE, "position\x00") + 10
	last := strings.last_index(MAP_SAMPLE, "position\x00") + 10
	expected := make([]u8, len(MAP_SAMPLE))
	defer delete(expected)
	copy(expected, MAP_SAMPLE)
	copy(expected[start:], "\x02\x00\x00\x00\x80\x01\x00\x00\x20\xc0")
	copy(expected[last + 10:], "\x01\x00\x00\x34\x41")
	testing.expect(t, result == string(expected))
	items, parse_err := map_entities(result)
	defer delete(items)
	testing.expect_value(t, parse_err, .None)
	testing.expect_value(t, len(items), 2)
	for item, i in items {
		testing.expect_value(t, item.position, edits[i])
	}
}

@(test)
no_changes_owned_copy :: proc(t: ^testing.T) {
	result, err := with_positions(MAP_SAMPLE, {{-3, 1.5, 42}, {-3, 1.5, 42}})
	testing.expect_value(t, err, .None)
	if err != .None {return}
	defer delete(result)
	testing.expect(t, result == MAP_SAMPLE)
	source := MAP_SAMPLE
	testing.expect(t, raw_data(result) != raw_data(source))
	empty, second := with_positions(SAMPLE, nil)
	testing.expect_value(t, second, .None)
	testing.expect(t, empty == SAMPLE)
	delete(empty)
}

@(test)
reject_partial_edits :: proc(t: ^testing.T) {
	values: [3][3]f64
	for n in ([]int{0, 1, 3}) {
		result, err := with_positions(MAP_SAMPLE, values[:n])
		testing.expect_value(t, err, .Malformed)
		testing.expect(t, result == "")
	}
	invalid := []u64 {
		0x7ff8000000000000,
		0x7ff0000000000000,
		0xfff0000000000000,
		0x7fefffffffffffff,
		1,
	}
	for bits in invalid {
		values[1][1] = transmute(f64)bits
		result, err := with_positions(MAP_SAMPLE, values[:2])
		testing.expect_value(t, err, .Malformed)
		testing.expect(t, result == "")
	}
	broken := make([]u8, len(MAP_SAMPLE))
	defer delete(broken)
	copy(broken, MAP_SAMPLE)
	broken[len(broken) - 5] = 0x80
	result, err := with_positions(string(broken), values[:2])
	testing.expect_value(t, err, .Malformed)
	testing.expect(t, result == "")
}
