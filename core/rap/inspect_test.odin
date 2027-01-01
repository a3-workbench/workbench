// SPDX-License-Identifier: MPL-2.0
package rap

import "core:testing"

// Constructed in place from the wire grammar. All offsets are absolute.
END :: "\x70\x00\x00\x00"
SAMPLE ::
	"\x00raP\x00\x00\x00\x00\x08\x00\x00\x00" +
	END +
	"\x00\x02\x01\x02version\x00\x36\x00\x00\x00" +
	"\x00Mission\x00\x31\x00\x00\x00" +
	END +
	"\x00\x01\x00Entities\x00\x45\x00\x00\x00" +
	END +
	"\x00\x01\x00Item0\x00\x56\x00\x00\x00" +
	END +
	"\x00\x01\x01\x00dataType\x00Waypoint\x00" +
	END +
	"\x00\x00\x00\x00"

@(test)
read_counts :: proc(t: ^testing.T) {
	info, err := inspect(SAMPLE)
	testing.expect_value(t, err, .None)
	testing.expect_value(t, info, Summary{54, 3, 1, 1})
}

@(test)
truncated_input :: proc(t: ^testing.T) {
	source := SAMPLE
	for end in 0 ..< len(source) {
		info, err := inspect(source[:end])
		testing.expect(t, err != .None)
		testing.expect_value(t, info, Summary{})
	}
}

@(test)
reject_offsets_and_unknown_types :: proc(t: ^testing.T) {
	data := make([]u8, len(SAMPLE))
	defer delete(data)
	// Header, version, class offsets, parent/child ends, data type, enum table.
	offsets := []int{0, 8, 12, 28, 41, 45, 61, 65, 78, 82, 88, 108, 112}
	for index in offsets {
		copy(data, SAMPLE)
		data[index] = 255
		info, err := inspect(string(data))
		testing.expect(t, err != .None)
		testing.expect_value(t, info, Summary{})
	}
	copy(data, SAMPLE)
	data[41] = 16
	_, err := inspect(string(data))
	testing.expect_value(t, err, .Malformed)
}

@(test)
check_bounds :: proc(t: ^testing.T) {
	r := Reader {
		data   = "\x80\x01",
		budget = 128,
	}
	testing.expect_value(t, count(&r), 128)
	testing.expect_value(t, r.err, .None)
	r = Reader {
		data   = "\xff\xff\xff\xff\xff",
		budget = 128,
	}
	count(&r)
	testing.expect_value(t, r.err, .Malformed)
	r = Reader {
		data   = "\x80\x01",
		budget = 127,
	}
	count(&r)
	testing.expect_value(t, r.err, .Limit)
	r = Reader {
		data = "unterminated",
	}
	text(&r)
	testing.expect_value(t, r.err, .Truncated)
	r = Reader{}
	body(&r, .Other, 129)
	testing.expect_value(t, r.err, .Limit)
}

@(test)
nested_arrays :: proc(t: ^testing.T) {
	r := Reader {
		data   = "\x02\x00test\x00\x03\x01\x02\x01\x00\x00\x00",
		budget = 3,
	}
	skip_value(&r, 3, 0)
	testing.expect_value(t, r.err, .None)
	testing.expect_value(t, r.at, len(r.data))
	testing.expect_value(t, r.budget, 0)
	r = Reader{}
	skip_value(&r, 3, 128)
	testing.expect_value(t, r.err, .Limit)
}
