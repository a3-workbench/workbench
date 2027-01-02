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

layer_uv :: proc(t: [6]f32, p: [2]f32) -> [2]f32 {
	return {p.x * t[0] + p.y * t[2] + t[4], p.x * t[1] + p.y * t[3] + t[5]}
}

bind_sections :: proc(s: ^Scenery, shape: ^Shape) {
	m := &shape.materials
	if len(m.layers) == 0 {return}
	defer odol.destroy_layers(m)
	transforms: [32][6]f32
	for &layer in m.layers {
		for slot, i in layer.slots {if slot >= 0 {transforms[slot] = layer.transform[i]}}
		mask := raster.Material {
			brightness = 1,
		}
		if layer.mask != "" && len(m.secondary) == len(m.uv) {
			mask.image, _ = library.read_texture(&s.data.archive, layer.mask, 256)
			// This texture stores blend weights, not coverage.
			for i := 3; i < len(mask.image.pixels); i += 4 {mask.image.pixels[i] = 255}
		}
		for &slot, i in m.faces {
			if slot != layer.primary {continue}
			face := shape.geometry.faces[i]
			sample: raster.Pixel
			if mask.image.width > 0 {
				uv := m.secondary
				center := (uv[face[0]] + uv[face[1]] + uv[face[2]]) / 3
				sample = raster.sample(&mask, layer_uv(layer.mask_transform, center))
			}
			index := layer_choice(&layer, sample, shape)
			if index >= 0 {slot = layer.slots[index]}
		}
		delete(mask.image.pixels)
	}
	apply_layer_uvs(shape, transforms)
}

// A wall and floor may share a vertex but apply different RVMAT scales.
// Split only the conflicting corners so the GPU, software renderer and
// picking all sample the same UVs regardless of section order.
apply_layer_uvs :: proc(shape: ^Shape, transforms: [32][6]f32) {
	m := &shape.materials
	g := &shape.geometry
	original := make([][2]f32, len(m.uv))
	defer delete(original)
	copy(original, m.uv)
	assigned := make([]bool, len(m.uv))
	defer delete(assigned)
	extra: [dynamic][2]f32
	defer delete(extra)
	for &face, i in g.faces {
		slot := m.faces[i]
		if slot < 0 || slot >= len(transforms) {continue}
		t := transforms[slot]
		for &corner in face {
			p := original[corner]
			uv := layer_uv(t, p) if t != [6]f32{} else p
			if !assigned[corner] {
				assigned[corner] = true
				m.uv[corner] = uv
			} else if m.uv[corner] != uv {
				pos := g.vertices[corner]
				corner = len(g.vertices)
				append(&g.vertices, pos)
				append(&extra, uv)
			}
		}
	}
	if len(extra) > 0 {
		uv := make([][2]f32, len(g.vertices))
		copy(uv, m.uv)
		copy(uv[len(m.uv):], extra[:])
		delete(m.uv)
		m.uv = uv
	}
}
