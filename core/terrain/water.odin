// SPDX-License-Identifier: MPL-2.0
package terrain

// Sample consistent, wind-stretched bands of reflection across tile boundaries.
// Use height-grid coordinates so the same surface shows in overview and detail.
@(private)
reflection :: proc(x, y: f32) -> f32 {
	u := x + 0.25 * y
	v := 4 * y + 0.5 * x
	i, j := u32(u), u32(v)
	s, t := u - f32(i), v - f32(j)
	hash := proc(a, b: u32) -> f32 {
		n := a * 0x1f123bb5 + b * 0x5f356495
		n = (n ~ (n >> 16)) * 0x7feb352d
		return f32(n >> 24) * (1.0 / 32.0) - 4
	}
	a := hash(i, j) * (1 - s) + hash(i + 1, j) * s
	b := hash(i, j + 1) * (1 - s) + hash(i + 1, j + 1) * s
	return a * (1 - t) + b * t
}

// Sample a bilinear height cell. footprint is the texel width in height cells.
// The caller validates the grid, coordinates and pixel slice once per image.
water_pixel :: proc(
	pixel: []u8,
	heights: []f32,
	grid, col, row: int,
	fx, fy, footprint: f32,
	offset: [2]int = {},
) {
	i := row * grid + col
	a, b := heights[i], heights[i + 1]
	c, d := heights[i + grid], heights[i + grid + 1]
	if min(a, b, c, d) >= 0 {return}
	south, north := a + (b - a) * fx, c + (d - c) * fx
	h := south + (north - south) * fy
	coverage: f32 = 1
	if max(a, b, c, d) >= 0 {
		// Project the texel onto the slope normal. Only blend within a
		// half-texel of the zero contour, including its dry side.
		east := (b - a) * (1 - fy) + (d - c) * fy
		width := (abs(east) + abs(north - south)) * min(1, footprint)
		if h >= 0.5 * width {return}
		if width > 0 {coverage = min(1, 0.5 - h / width)}
	}
	// Red light attenuates sooner than green and blue. Smooth falloff
	// keeps the shelf visible without painting constant-depth contours.
	depth := max(0, -h)
	shelf := 1 / (1 + depth * 0.065)
	sand := 1 / (1 + depth * 0.52)
	glint: f32
	if footprint < 2 {
		glint =
			reflection(f32(col + offset.x) + fx, f32(row + offset.y) + fy) / (1 + footprint * 1.6)
	}
	sea := [3]f32 {
		26 + 74 * sand * sand,
		55 + 98 * shelf * shelf + 22 * sand,
		75 + 84 * shelf * shelf + 13 * sand,
	}
	for channel, k in sea {
		base := f32(pixel[k])
		pixel[k] = u8(base + coverage * (channel + glint - base) + 0.5)
	}
	pixel[3] = 255
}
