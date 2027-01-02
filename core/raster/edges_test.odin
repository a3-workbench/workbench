// SPDX-License-Identifier: MPL-2.0
package raster
import "core:testing"

@(test)
edge_filter :: proc(t: ^testing.T) {
	f: Frame
	defer destroy(&f)
	testing.expect(t, begin(&f, 8, 8))
	out: [64]Pixel
	for &p, i in f.pixels {p = {0, 0, 0, 255}; if i % 8 >= 4 {p = {255, 255, 255, 255}}}
	smooth_edges(&f, out[:], 0, 8, false)
	for p, i in out {testing.expect(t, p == f.pixels[i])}
	f.pixels[27] = {255, 255, 255, 255}
	smooth_edges(&f, out[:], 0, 4, false)
	smooth_edges(&f, out[:], 4, 8, false)
	testing.expect(t, out[27].r < 255 && out[27].r > 100 && f.pixels[27].r == 255)
	normal := out[27].r
	smooth_edges(&f, out[:], 0, 8, true)
	testing.expect(t, out[27].r < normal)
	f.pixels[26].a = 0
	smooth_edges(&f, out[:], 0, 8, true)
	testing.expect(t, out[27] == f.pixels[27] && out[26].a == 0)
}
