// SPDX-License-Identifier: MPL-2.0
package texture

import "../paa"
import "core:image"
import "core:image/png"

Edit :: struct {
	flip_x, flip_y: bool,
	width, height:  int,
	alpha:          Maybe(u8),
}

valid_size :: proc(w, h: int) -> bool {
	return w > 0 && h > 0 && w <= 8192 && h <= 8192 && w * h <= 4096 * 4096
}

load_png :: proc(data: []u8) -> (paa.Image, bool) {
	header, err := png.load_from_bytes(data, {.return_header, .do_not_decompress_image})
	if err != nil {return {}, false}
	defer image.destroy(header)
	if !valid_size(header.width, header.height) || header.depth != 8 {return {}, false}

	decoded, load_err := png.load_from_bytes(data, {.alpha_add_if_missing})
	if load_err != nil {return {}, false}
	defer image.destroy(decoded)
	if decoded.width != header.width ||
	   decoded.height != header.height ||
	   decoded.channels != 4 ||
	   decoded.depth != 8 ||
	   len(decoded.pixels) != decoded.width * decoded.height * 4 {
		return {}, false
	}
	pixels := make([]u8, len(decoded.pixels))
	copy(pixels, decoded.pixels[:])
	return paa.Image{decoded.width, decoded.height, pixels}, true
}

// Sample at pixel centers. The input remains available for undo.
edit :: proc(src: paa.Image, options: Edit) -> (image.Image, bool) {
	if !valid_size(src.width, src.height) ||
	   len(src.pixels) != src.width * src.height * 4 {return {}, false}
	w, h := options.width, options.height
	if w == 0 && h == 0 {w, h = src.width, src.height}
	if !valid_size(w, h) {return {}, false}
	result := image.Image {
		width    = w,
		height   = h,
		channels = 4,
		depth    = 8,
		pixels   = make([dynamic]u8, w * h * 4),
	}
	for y in 0 ..< h {
		sy := (2 * y + 1) * src.height / (2 * h)
		if options.flip_y {sy = src.height - 1 - sy}
		for x in 0 ..< w {
			sx := (2 * x + 1) * src.width / (2 * w)
			if options.flip_x {sx = src.width - 1 - sx}
			offset := (sy * src.width + sx) * 4
			dest := (y * w + x) * 4
			copy(result.pixels[dest:dest + 4], src.pixels[offset:offset + 4])
			if alpha, ok := options.alpha.?; ok {result.pixels[dest + 3] = alpha}
		}
	}
	return result, true
}
