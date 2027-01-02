// SPDX-License-Identifier: MPL-2.0
package terrain

import "core:testing"

@(test)
shoreline_coverage :: proc(t: ^testing.T) {
	grid := [?]f32{-1, 1, -1, 1}
	land := [4]u8{200, 180, 130, 255}
	prev := u8(0)
	for x in 0 ..< 5 {
		p := land
		water_pixel(p[:], grid[:], 2, 0, 0, 0.25 + f32(x) * 0.125, 0.5, 0.5)
		testing.expect(t, p[0] > prev)
		prev = p[0]
		if x == 4 {testing.expect(t, p == land)}
	}
}

@(test)
shelf_attenuation :: proc(t: ^testing.T) {
	prev := u8(255)
	for h in ([5]f32{-0.01, -2, -12, -40, -100}) {
		grid := [4]f32{h, h, h, h}
		p: [4]u8
		water_pixel(p[:], grid[:], 2, 0, 0, 0.5, 0.5, 1)
		testing.expect(t, p[1] < prev && p[3] == 255)
		prev = p[1]
	}
}
