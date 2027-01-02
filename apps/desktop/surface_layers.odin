// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/odol"
import "../../core/raster"

// Resolve at the triangle centroid during model streaming. Keep the same
// material for color, shadow and picking without a second per-pixel sampler.
layer_choice :: proc(layer: ^odol.Layer_Set, mask: raster.Pixel, shape: ^Shape) -> int {
	r, g, b := int(mask.r), int(mask.g), int(mask.b)
	weights := [4]int{max(0, 255 - r - g - b), r, g, b}
	selected, weight := -1, -1
	for slot, i in layer.slots {
		if slot < 0 || slot >= len(shape.textures) || shape.textures[slot].width == 0 {continue}
		if weights[i] > weight {selected, weight = i, weights[i]}
	}
	return selected
}

bind_sections :: proc(s: ^Scenery, shape: ^Shape) {
	m := &shape.materials
	if len(m.layers) == 0 {return}
	defer odol.destroy_layers(m)
	// A point shared by adjacent triangles must only be transformed once.
	assigned := make([]bool, len(m.uv))
	defer delete(assigned)
	for &layer in m.layers {
		mask := raster.Material {
			brightness = 1,
		}
		if layer.mask != "" && len(m.secondary) == len(m.uv) {
			mask.image, _ = library.read_texture(&s.data.archive, layer.mask, 256)
		}
		for &slot, i in m.faces {
			if slot != layer.primary {continue}
			face := shape.geometry.faces[i]
			sample: raster.Pixel
			if mask.image.width > 0 {
				uv := m.secondary
				center := (uv[face[0]] + uv[face[1]] + uv[face[2]]) / 3
				sample = raster.sample(&mask, center)
			}
			index := layer_choice(&layer, sample, shape)
			if index < 0 {continue}
			slot = layer.slots[index]
			t := layer.transform[index]
			for point in face {
				if assigned[point] {continue}
				assigned[point] = true
				u, v := m.uv[point].x, m.uv[point].y
				m.uv[point] = {u * t[0] + v * t[2] + t[4], u * t[1] + v * t[3] + t[5]}
			}
		}
		delete(mask.image.pixels)
	}
}
