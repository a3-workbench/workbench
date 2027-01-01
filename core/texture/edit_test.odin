// SPDX-License-Identifier: MPL-2.0
package texture

import "../paa"
import "core:image/png"
import "core:testing"

@(test)
transforms :: proc(t: ^testing.T) {
	src := paa.Image{2, 2, []u8{1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16}}
	result, ok := edit(src, {width = 4, height = 2, flip_x = true, flip_y = true, alpha = u8(0)})
	testing.expect(t, ok)
	if !ok {return}
	defer delete(result.pixels)
	samples := [8]u8{13, 13, 9, 9, 5, 5, 1, 1}
	for red, i in samples {
		testing.expect(t, result.pixels[i * 4] == red)
		testing.expect(t, result.pixels[i * 4 + 1] == red + 1)
		testing.expect(t, result.pixels[i * 4 + 2] == red + 2)
		testing.expect(t, result.pixels[i * 4 + 3] == 0)
	}
	testing.expect(t, src.pixels[3] == 4)
}

@(test)
png_roundtrip :: proc(t: ^testing.T) {
	src := paa.Image{2, 1, []u8{11, 92, 3, 124, 5, 61, 7, 0}}
	result, ok := edit(src, {})
	testing.expect(t, ok)
	if !ok {return}
	defer delete(result.pixels)
	raw: [dynamic]u8
	defer delete(raw)
	testing.expect(t, png.save_to_buffer(&raw, &result) == nil)
	decoded, valid := load_png(raw[:])
	testing.expect(t, valid)
	if !valid {return}
	defer delete(decoded.pixels)
	testing.expect(t, decoded.width == 2 && decoded.height == 1)
	testing.expect(t, string(decoded.pixels) == string(src.pixels))
	_, bad := load_png(raw[:len(raw) / 2])
	testing.expect(t, !bad)
}

@(test)
reject_invalid_edit :: proc(t: ^testing.T) {
	src := paa.Image{1, 1, []u8{1, 2, 3, 255}}
	sizes := [][2]int{{-1, 2}, {10, 0}, {8193, 1}, {8192, 8192}}
	for size in sizes {
		_, ok := edit(src, {width = size[0], height = size[1]})
		testing.expect(t, !ok)
	}
	_, ok := edit({2, 2, src.pixels}, {})
	testing.expect(t, !ok)
}
