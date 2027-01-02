// SPDX-License-Identifier: MPL-2.0
package pbo

import "core:testing"

@(test)
terrain_skips_legacy_names :: proc(t: ^testing.T) {
	// One auxiliary record followed by an ASCII terrain path and terminator.
	legacy :: "config \x97 \xea.cpp"
	world :: "map.wrp"
	first :: len(legacy) + 21
	header :: first + len(world) + 21 + 21
	data: [header]byte
	copy(data[:], legacy)
	data[first - 4] = 3
	copy(data[first:], world)
	data[header - 25] = 7
	index := Index {
		storage = data[:],
	}
	defer delete(index.entries)
	testing.expect(t, parse_header(&index, header + 10) != "")
	testing.expect(t, parse_header(&index, header + 10, true) == "")
	if len(index.entries) != 1 {testing.expect(t, false); return}
	testing.expect_value(t, index.entries[0], Entry{world, header + 3, 7, false, 0})
	clear(&index.entries)
	testing.expect(t, parse_header(&index, header + 9, true) != "")
	clear(&index.entries)
	data[len(legacy) + 1] = 7
	testing.expect(t, parse_header(&index, header + 10, true) != "")
}

@(test)
terrain_rejects_unsafe_names :: proc(t: ^testing.T) {
	names := []string {
		"\xff/../b",
		"a/./\xff",
		"\xff//b",
		"\\\xff",
		"\xff:\\file",
		"\xff\nb",
		"a\x7f\xff",
	}
	for name in names {
		data: [64]byte
		copy(data[:], name)
		index := Index {
			storage = data[:len(name) + 42],
		}
		defer delete(index.entries)
		testing.expect(t, parse_header(&index, i64(len(index.storage)), true) != "")
	}
}

@(test)
terrain_counts_skipped_records :: proc(t: ^testing.T) {
	data := make([]byte, (MAX_ENTRIES + 1) * 22 + 21)
	defer delete(data)
	for i in 0 ..= MAX_ENTRIES {data[i * 22] = 0xff}
	index := Index {
		storage = data,
	}
	defer delete(index.entries)
	testing.expect_value(t, parse_header(&index, i64(len(data)), true), "too many PBO entries")
}
