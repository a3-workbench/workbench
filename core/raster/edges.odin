// SPDX-License-Identifier: MPL-2.0
package raster

// A contrast test skips smooth areas. Compare opposing gradients to protect
// straight edges and blend only stair steps, thin lines and isolated samples.
// Each worker reads the original frame and writes separate output rows.
smooth_edges :: proc(f: ^Frame, dst: []Pixel, first, end: int, strong: bool) {
	w := f.width
	if len(dst) != len(f.pixels) || w < 1 {return}
	src := f.pixels
	for y in max(first, 0) ..< min(end, f.height) {
		row := y * w
		copy(dst[row:row + w], src[row:row + w])
		if y == 0 || y == f.height - 1 || w < 3 {continue}
		for i in row + 1 ..< row + w - 1 {
			p := src[i]
			if p.a != 255 {continue}
			left, right, top, bottom := src[i - 1], src[i + 1], src[i - w], src[i + w]
			if min(left.a, right.a, top.a, bottom.a) < 255 {continue}
			center := luminance(p)
			l, r := luminance(left) - center, luminance(right) - center
			t, b := luminance(top) - center, luminance(bottom) - center
			span := max(0, l, r, t, b) - min(0, l, r, t, b)
			if span < max(12, center / 10) {continue}
			across, down := abs(l) + abs(r), abs(t) + abs(b)
			// A single sharp, axis-aligned step needs no filtering.
			if (min(across, down) < span / 6 && max(l * r, t * b) <= 0) {continue}
			weight := min(32, abs(l + r + t + b) * 12 / span)
			if strong {weight = min(46, weight * 3 / 2)}
			if weight < 2 {continue}
			for ch in 0 ..< 3 {
				sum := int(left[ch]) + int(right[ch]) + int(top[ch]) + int(bottom[ch])
				dst[i][ch] = u8((int(p[ch]) * (256 - 4 * weight) + sum * weight + 128) >> 8)
			}
		}
	}
}

@(private)
luminance :: proc(p: Pixel) -> int {return (int(p.r) * 3 + int(p.g) * 6 + int(p.b)) / 10}
