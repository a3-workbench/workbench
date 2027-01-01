// SPDX-License-Identifier: MPL-2.0
package paa

import "core:testing"

@(private)
pixel :: proc(image: Image, x, y: int) -> [4]u8 {
	i := 4 * (y * image.width + x)
	p := image.pixels[i:i + 4]
	return {p[0], p[1], p[2], p[3]}
}

@(test)
dxt1_clipped_blocks :: proc(t: ^testing.T) {
	// odinfmt: disable
	data := []u8{
		1, 255, 'G', 'G', 'A', 'T', 'C', 'G', 'V', 'A', 4, 0, 0, 0, 0, 0, 0, 0,
		0, 0, 5, 0, 5, 0, 32, 0, 0,
		0, 248, 31, 0, 228, 0, 0, 0, // Red, blue and two interpolated colors.
		0, 0, 255, 255, 3, 2, 1, 0, // Transparent, gray, white, black.
		224, 7, 0, 0, 0, 0, 0, 0,
		255, 255, 0, 0, 0, 0, 0, 0,
		0, 0, 0, 0, 0, 0,
	}
	// odinfmt: enable
	image, err := decode(data)
	testing.expect(t, err == .None)
	if err != .None {return}
	defer delete(image.pixels)
	testing.expect(t, image.width == 5 && image.height == 5 && len(image.pixels) == 100)
	testing.expect(t, pixel(image, 0, 0) == [4]u8{255, 0, 0, 255})
	testing.expect(t, pixel(image, 1, 0) == [4]u8{0, 0, 255, 255})
	testing.expect(t, pixel(image, 2, 0) == [4]u8{170, 0, 85, 255})
	testing.expect(t, pixel(image, 3, 0) == [4]u8{85, 0, 170, 255})
	testing.expect(t, pixel(image, 4, 0) == [4]u8{})
	testing.expect(t, pixel(image, 4, 1) == [4]u8{127, 127, 127, 255})
	testing.expect(t, pixel(image, 0, 4) == [4]u8{0, 255, 0, 255})
	testing.expect(t, pixel(image, 4, 4) == [4]u8{255, 255, 255, 255})
}

@(test)
dxt5_alpha :: proc(t: ^testing.T) {
	// Both halves use alpha selectors 0 through 7, including a byte boundary.
	// odinfmt: disable
	data := []u8{
		5, 255, 0, 0, 4, 0, 4, 0, 16, 0, 0,
		10, 110, 0x88, 0xc6, 0xfa, 0x88, 0xc6, 0xfa,
		0, 0, 255, 255, 255, 255, 255, 255,
	}
	// odinfmt: enable
	alphas := [2][8]u8{{10, 110, 30, 50, 70, 90, 0, 255}, {210, 0, 180, 150, 120, 90, 60, 30}}
	for values in alphas {
		data[11], data[12] = values[0], values[1]
		image, err := decode(data)
		testing.expect(t, err == .None)
		if err != .None {return}
		defer delete(image.pixels)
		for i in 0 ..< 16 {
			testing.expect(t, pixel(image, i % 4, i / 4) == [4]u8{170, 170, 170, values[i % 8]})
		}
	}
}

@(test)
invalid_header :: proc(t: ^testing.T) {
	// odinfmt: disable
	data := []u8{
		1, 255, 'G', 'G', 'A', 'T', 'C', 'G', 'V', 'A', 4, 0, 0, 0, 0, 0, 0, 0,
		0, 0, 4, 0, 4, 0, 8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	}
	// odinfmt: enable
	for i in 0 ..< len(data) {
		image, err := decode(data[:i])
		testing.expect(t, err != .None && image.pixels == nil)
	}
	cases := []struct {
		offset:   int,
		value:    u8,
		expected: Error,
	} {
		{0, 3, .Unsupported_Format},
		{13, 255, .Truncated},
		{18, 1, .Palette},
		{20, 0, .Dimensions},
		{21, 128, .LZO},
		{23, 127, .Dimensions},
		{24, 7, .Size_Mismatch},
		{26, 1, .Size_Mismatch},
	}
	for c in cases {
		old := data[c.offset]
		data[c.offset] = c.value
		image, err := decode(data)
		testing.expect(t, err == c.expected && image.pixels == nil)
		data[c.offset] = old
	}
	copy(data[6:10], transmute([]u8)string("ZIWS"))
	_, err := decode(data)
	testing.expect(t, err == .Unsupported_Tag)
}
