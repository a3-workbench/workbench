// SPDX-License-Identifier: MPL-2.0
package terrain

import "../paa"
import "core:math"

// North-up relief for worlds without a complete set of georeferenced layers.
// The work and output memory are capped independently of the source resolution.
relief_image :: proc(samples: []f32, side: int, size: f64) -> paa.Image {
	if side < 2 ||
	   side > 8192 ||
	   len(samples) != side * side ||
	   !(size > 0 && size <= 1e7) {return {}}
	n := min(2048, side)
	img := new_ocean(n)
	step := size / f64(side)
	for y in 0 ..< n {
		row := min(side - 1, ((2 * (n - y) - 1) * side + n) / (2 * n))
		above, below := min(row + 1, side - 1) * side, max(0, row - 1) * side
		for x in 0 ..< n {
			col := min(side - 1, ((2 * x + 1) * side + n) / (2 * n))
			i := row * side + col
			h := f64(samples[i])

			east :=
				f64(
					samples[row * side + min(col + 1, side - 1)] -
					samples[row * side + max(0, col - 1)],
				) /
				(2 * step)
			north := f64(samples[above + col] - samples[below + col]) / (2 * step)
			light := clamp(
				0.45 +
				(0.56 + 0.55 * east - 0.45 * north) / math.sqrt(1 + east * east + north * north),
				0.35,
				1.35,
			)
			mix := clamp(h / 600, 0, 1)
			base := [3]f64{95 + 67 * mix, 126 + 24 * mix, 95 + 31 * mix}
			for c, j in base {img.pixels[4 * (y * n + x) + j] = u8(c * light)}
		}
	}
	shade_water(img, samples, side)
	return img
}
