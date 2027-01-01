// SPDX-License-Identifier: MPL-2.0
package paa

import "core:testing"

@(test)
mip_navigation :: proc(t: ^testing.T) {
	data := []u8 {
		1,
		255,
		0,
		0,
		4,
		0,
		4,
		0,
		8,
		0,
		0,
		0,
		248,
		0,
		0,
		0,
		0,
		0,
		0,
		2,
		0,
		2,
		0,
		8,
		0,
		0,
		31,
		0,
		0,
		0,
		0,
		0,
		0,
		0,
		0,
		0,
		0,
		0,
		0,
		0,
	}
	testing.expect(t, mip_count(data) == 2)
	img, err := decode(data, 1)
	defer delete(img.pixels)
	testing.expect(
		t,
		err == .None && img.width == 2 && img.height == 2 && pixel(img, 1, 1).b == 255,
	)
	for i in 19 ..< 34 {
		testing.expect(t, mip_count(data[:i]) == 1)
		_, bad := decode(data[:i], 1)
		testing.expect(t, bad != .None)
	}
	for level in ([3]int{-1, 2, Max_Mips}) {
		_, bad := decode(data, level)
		testing.expect(t, bad != .None)
	}
}
