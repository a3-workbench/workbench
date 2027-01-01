// SPDX-License-Identifier: MPL-2.0
package face

import "../texture"
import "core:image/jpeg"
import "core:testing"

@(test)
paint_history :: proc(t: ^testing.T) {
	layer := init()
	defer destroy(&layer)
	for i in 0 ..< History + 2 {
		remember(&layer)
		stroke(&layer, {0, 0}, {10, 0}, 1, {u8(i + 1), 2, 3, 100}, true)
	}
	testing.expect_value(t, layer.pixels[(Side - 1) * 4], u8(History + 2))
	for i in 0 ..< History {
		testing.expect(t, step(&layer, false))
		testing.expect_value(t, layer.pixels[4], u8(History + 1 - i))
	}
	testing.expect(t, !step(&layer, false))
	testing.expect(t, step(&layer, true))
	remember(&layer)
	stroke(&layer, {0, 0}, {0, 0}, 3, {}, false)
	testing.expect_value(t, layer.pixels[3], u8(0))
	testing.expect(t, !step(&layer, true))
}

@(test)
paint_export :: proc(t: ^testing.T) {
	layer := init()
	defer destroy(&layer)
	stroke(&layer, {0, 0}, {20, 0}, 2, {255, 0, 0, 100}, false)
	_, without_base := encode(&layer, {}, true)
	testing.expect(t, !without_base)
	data, ok := encode(&layer, {}, false)
	defer delete(data)
	testing.expect(t, ok)
	img, valid := texture.load_png(data[:])
	defer delete(img.pixels)
	testing.expect(t, valid)
	if !valid {return}
	testing.expect_value(t, img.pixels[3], u8(100))
	testing.expect_value(t, img.pixels[Bytes - 1], u8(0))
	base, scaled := resize({1, 1, []u8{0, 0, 255, 255}})
	defer delete(base.pixels)
	testing.expect(t, scaled)
	full, composed := encode(&layer, base, false)
	defer delete(full)
	testing.expect(t, composed)
	flat, loaded := texture.load_png(full[:])
	defer delete(flat.pixels)
	testing.expect(t, loaded)
	if !loaded {return}
	testing.expect_value(t, flat.pixels[0], u8(100))
	testing.expect_value(t, flat.pixels[2], u8(155))
	jpg, saved := encode(&layer, base, true)
	defer delete(jpg)
	testing.expect(t, saved)
	decoded, read := load_jpeg(
		jpg[:],
	); defer delete(decoded.pixels); testing.expect(t, read && decoded.width == Side)
	header, err := jpeg.load_from_bytes(jpg[:], {.do_not_decompress_image})
	testing.expect(t, err == nil)
	if err != nil {return}
	defer jpeg.destroy(header)
	testing.expect(t, header.width == Side && header.height == Side)
}
