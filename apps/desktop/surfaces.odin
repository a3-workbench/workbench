// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/mesh"
import "../../core/odol"
import "../../core/paa"

free_shape :: proc(shape: ^Shape) {
	mesh.destroy(&shape.geometry)
	odol.destroy_materials(&shape.materials)
	for image in shape.textures {delete(image.pixels)}
	delete(shape.textures)
	shape^ = {}
}

bind_textures :: proc(s: ^Scenery, shape: ^Shape) -> int {
	m := shape.materials
	if len(m.uv) != len(shape.geometry.vertices) || len(m.faces) != len(shape.geometry.faces) {
		odol.destroy_materials(&shape.materials)
		return 0
	}
	sizes := [3]int{256, 512, 128}
	total := len(m.uv) * 8 + len(m.faces) * size_of(int)
	shape.textures = make([]paa.Image, min(32, len(m.paths)))
	for &image, i in shape.textures {
		if total >= 16 << 20 {break}
		decoded, found := library.read_texture(
			&s.data.archive,
			m.paths[i],
			sizes[desk.prefs.texture],
		)
		if !found {continue}
		image = decoded
		for j := 3; j < len(image.pixels); j += 4 {
			if image.pixels[j] < 100 {shape.cutouts[i] = true; break}
		}
		total += len(decoded.pixels)
	}
	return total
}
