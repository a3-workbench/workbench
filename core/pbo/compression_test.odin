// SPDX-License-Identifier: MPL-2.0
package pbo

import "core:testing"

@(test)
compressed_record :: proc(t: ^testing.T) {
	// Initial spaces, literal AB, overlapping distance-two copy of ABAB.
	src := [?]u8{6, 3, 0, 65, 66, 2, 1, 233, 1, 0, 0}
	dst: [9]u8
	testing.expect(t, unpack_record(src[:], dst[:]))
	testing.expect_value(t, string(dst[:]), "   ABABAB")
	for i in 0 ..< len(src) {testing.expect(t, !unpack_record(src[:i], dst[:]))}
	testing.expect(t, !unpack_record(src[:], dst[:8]))
	src[7] = 0
	testing.expect(t, !unpack_record(src[:], dst[:]))
	src[7] = 233
	src[5] = 0
	testing.expect(t, !unpack_record(src[:], dst[:]))
}

@(test)
compressed_size_limit :: proc(t: ^testing.T) {
	item := Entry {
		compressed    = true,
		original_size = 99,
		stored_size   = 20,
	}
	_, reason := read_compressed(nil, item, 98)
	testing.expect(t, reason != "")
	item.stored_size = 5
	_, impossible := read_compressed(nil, item, 100)
	testing.expect(t, impossible != "")
}
