// SPDX-License-Identifier: MPL-2.0
package pbo

import "core:testing"

@(test)
packed_offset :: proc(t: ^testing.T) {
	// One compressed file named x and a zero-length file named y.
	data: [65]byte
	data[0] = 'x'
	data[2], data[3], data[4], data[5] = 's', 'r', 'p', 'C'
	data[6] = 100
	data[18] = 12
	data[22] = 'y'
	index := Index {
		storage = data[:],
	}
	defer delete(index.entries)
	testing.expect(t, parse_header(&index, 77) == "")
	testing.expect(t, len(index.entries) == 2)
	if len(index.entries) == 2 {
		testing.expect(t, index.entries[0].offset == 65)
		testing.expect(t, index.entries[0].compressed)
		testing.expect(t, index.entries[1].offset == 77)
	}
}

@(test)
reject_bad_headers :: proc(t: ^testing.T) {
	for name in ([]string{"../escape", "a/../b", "/file", "C:\\file", "a\nb", "a//b", "\x1b[1m"}) {
		testing.expect(t, !safe_path(name))
	}
	data: [43]byte
	data[0] = 'x'
	index := Index {
		storage = data[:],
	}
	defer delete(index.entries)
	data[2] = 1
	testing.expect(t, parse_header(&index, 43) != "")
	data[2] = 0
	data[42] = 1
	testing.expect(t, parse_header(&index, 43) != "")
	clear(&index.entries)
	data[42] = 0
	data[21] = 0xff
	testing.expect(t, parse_header(&index, 43) != "")
}
