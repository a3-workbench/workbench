// SPDX-License-Identifier: MPL-2.0
package paa

Image :: struct {
	width, height: int,
	pixels:        []u8,
}

Error :: enum {
	None,
	Truncated,
	Unsupported_Format,
	Unsupported_Tag,
	Palette,
	LZO,
	Dimensions,
	Size_Mismatch,
}

@(private)
le16 :: proc(data: []u8) -> int {
	return int(data[0]) | int(data[1]) << 8
}

@(private)
le24 :: proc(data: []u8) -> int {
	return le16(data) | int(data[2]) << 16
}

// Decode the first mipmap only. Caller owns the returned RGBA8 buffer.
decode :: proc(data: []u8) -> (Image, Error) {
	if len(data) < 2 {return {}, .Truncated}
	format := le16(data)
	if format != 0xff01 && format != 0xff05 {return {}, .Unsupported_Format}
	dxt5 := format == 0xff05

	rest := data[2:]
	for len(rest) >= 4 && string(rest[:4]) == "GGAT" {
		if len(rest) < 12 {return {}, .Truncated}
		tag := string(rest[4:8])
		if tag == "ZIWS" || tag == "CORP" {return {}, .Unsupported_Tag}
		size := u32(le24(rest[8:])) | u32(rest[11]) << 24
		if u64(size) > u64(len(rest) - 12) {return {}, .Truncated}
		rest = rest[12 + int(size):]
	}
	if len(rest) < 9 {return {}, .Truncated}
	if le16(rest) != 0 {return {}, .Palette}
	width, height := le16(rest[2:]), le16(rest[4:])
	compressed := width & 0x8000 != 0
	width &= 0x7fff
	// Bound output memory to 64 MiB even with forged dimensions.
	if width == 0 || height == 0 || width > 8192 || height > 8192 || width * height > 4096 * 4096 {
		return {}, .Dimensions
	}
	length := le24(rest[6:])
	stride := dxt5 ? 16 : 8
	cols, rows := (width + 3) / 4, (height + 3) / 4
	expected := cols * rows * stride
	if !compressed && length != expected {return {}, .Size_Mismatch}
	if length > len(rest) - 9 {return {}, .Truncated}
	blocks := rest[9:9 + length]
	scratch: []u8
	defer delete(scratch)
	if compressed {
		scratch = make([]u8, expected)
		if !unpack_lzo1x(blocks, scratch) {return {}, .LZO}
		blocks = scratch
	}

	image := Image{width, height, make([]u8, width * height * 4)}
	for y in 0 ..< rows {
		for x in 0 ..< cols {
			start := (y * cols + x) * stride
			draw_block(image, x * 4, y * 4, blocks[start:start + stride], dxt5)
		}
	}
	return image, .None
}

@(private)
rgb565 :: proc(value: int) -> [4]u8 {
	r, g, b := value >> 11, (value >> 5) & 63, value & 31
	return {u8(r << 3 | r >> 2), u8(g << 2 | g >> 4), u8(b << 3 | b >> 2), 255}
}

@(private)
color_table :: proc(data: []u8, dxt5: bool) -> (colors: [4][4]u8) {
	a, b := le16(data), le16(data[2:])
	colors[0], colors[1] = rgb565(a), rgb565(b)
	// BC1 reserves index 3 for transparency when the endpoints are reversed.
	steps := dxt5 || a > b ? 3 : 2
	for i in 1 ..< steps {
		for channel in 0 ..< 4 {
			c0, c1 := int(colors[0][channel]), int(colors[1][channel])
			colors[i + 1][channel] = u8(((steps - i) * c0 + i * c1) / steps)
		}
	}
	return
}

@(private)
alpha_table :: proc(a, b: u8) -> (alpha: [8]u8) {
	alpha[0], alpha[1], alpha[7] = a, b, 255
	steps := a > b ? 7 : 5
	for i in 1 ..< steps {
		alpha[i + 1] = u8(((steps - i) * int(a) + i * int(b)) / steps)
	}
	return
}

@(private)
draw_block :: proc(image: Image, left, top: int, block: []u8, dxt5: bool) {
	rgb := block[len(block) - 8:]
	colors := color_table(rgb, dxt5)
	alpha: [8]u8
	indices: u64
	if dxt5 {
		alpha = alpha_table(block[0], block[1])
		indices = u64(le24(block[2:])) | u64(le24(block[5:])) << 24
	}
	for y in 0 ..< min(4, image.height - top) {
		for x in 0 ..< min(4, image.width - left) {
			selector := (rgb[4 + y] >> uint(2 * x)) & 3
			color := colors[selector]
			if dxt5 {
				color[3] = alpha[(indices >> uint(3 * (4 * y + x))) & 7]
			}
			offset := ((top + y) * image.width + left + x) * 4
			copy(image.pixels[offset:offset + 4], color[:])
		}
	}
}
