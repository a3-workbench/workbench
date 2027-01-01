// SPDX-License-Identifier: MPL-2.0
package paa

import "core:testing"

@(test)
compressed_mips :: proc(t: ^testing.T) {
	// One white RGB565 endpoint and six zero bytes.
	bc1 := []u8{1, 255, 0, 0, 4, 128, 4, 0, 9, 0, 0, 20, 255, 255, 0, 128, 0, 17, 0, 0}
	// One all-ones alpha block and one zero color block.
	bc3 := []u8{5, 255, 0, 0, 4, 128, 4, 0, 11, 0, 0, 18, 255, 193, 0, 0, 37, 0, 0, 17, 0, 0}
	samples := [][]u8{bc1, bc3}
	for src in samples {
		image, err := decode(src)
		testing.expect(t, err == .None)
		if err != .None {continue}
		defer delete(image.pixels)
		testing.expect(t, image.width == 4 && image.height == 4)
		c: u8 = src[0] == 1 ? 255 : 0
		for i in 0 ..< 16 {
			testing.expect(t, pixel(image, i % 4, i / 4) == [4]u8{c, c, c, 255})
		}
		for end in 11 ..< len(src) {
			src[8] = u8(end - 11)
			bad, status := decode(src[:end])
			testing.expect(t, status == .LZO && bad.pixels == nil)
		}
	}
}

@(test)
match_forms :: proc(t: ^testing.T) {
	small: [8]u8
	testing.expect(t, unpack_lzo1x([]u8{19, 'a', 'b', 5, 0, 'c', 64, 0, 17, 0, 0}, small[:]))
	testing.expect(t, string(small[:]) == "ababcccc")
	// 4 literal bytes, 2045 repeated bytes and a three-byte match 2049 bytes back.
	out: [2052]u8
	src := []u8{1, 1, 2, 3, 4, 32, 0, 0, 0, 0, 0, 0, 0, 227, 0, 0, 17, 0, 0}
	testing.expect(t, unpack_lzo1x(src, out[:2049]))
	testing.expect(t, out[2048] == 4)
	// A 2049-byte literal run selects the far short-match mode.
	long: [2063]u8
	long[8] = 246
	long[9] = 123
	long[2060] = 17
	testing.expect(t, unpack_lzo1x(long[:], out[:]))
	testing.expect(t, out[2049] == 123)
}

@(test)
malformed_lzo :: proc(t: ^testing.T) {
	out: [4]u8
	samples := [][]u8 {
		{17, 0, 0}, // Premature end.
		{18, 7, 68, 0, 17, 0, 0}, // Match before the first byte.
		{18, 7, 96, 0, 17, 0, 0}, // Output overrun.
		{18, 7, 65, 0, 8, 17, 0, 0}, // Extra literal exceeds available output.
		{18, 7, 64, 0, 17, 0, 0, 0}, // Trailing data.
		{18, 7, 64, 0, 18, 0, 0}, // Invalid terminator.
		{18, 7, 32, 0, 0, 0}, // Invalid extended length.
		{18, 7, 17, 4, 0}, // Invalid far reference.
	}
	for src in samples {
		testing.expect(t, !unpack_lzo1x(src, out[:]))
	}
}
