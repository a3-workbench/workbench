// SPDX-License-Identifier: MPL-2.0
package main

import "core:testing"

@(test)
texture_isolation :: proc(t: ^testing.T) {
	for channel in 0 ..< 6 {
		pixel := [4]u8{90, 66, 23, 54}
		expected := pixel
		if channel > 1 {
			for i in 0 ..< 3 {expected[i] = pixel[channel - 2]}
		}
		if channel != 0 {expected.a = 255}
		texture_channels(pixel[:], channel)
		testing.expect(t, pixel == expected)
	}
}
