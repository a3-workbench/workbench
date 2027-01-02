// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/odol"
import "../../core/paa"
import "core:testing"

@(test)
layer_masks :: proc(t: ^testing.T) {
	layer := odol.Layer_Set {
		slots = {0, 1, 2, 3},
	}
	images: [4]paa.Image
	for &img in images {img.width = 1}
	shape := Shape {
		textures = images[:],
	}
	testing.expect(t, layer_choice(&layer, {}, &shape) == 0)
	testing.expect(t, layer_choice(&layer, {224, 2, 5, 255}, &shape) == 1)
	testing.expect(t, layer_choice(&layer, {0, 230, 9, 255}, &shape) == 2)
	testing.expect(t, layer_choice(&layer, {0, 0, 255, 255}, &shape) == 3)
	images[3].width = 0
	testing.expect(t, layer_choice(&layer, {0, 0, 255, 255}, &shape) == 0)
}
