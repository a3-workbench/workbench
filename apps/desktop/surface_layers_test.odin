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

@(test)
shared_floor_corners :: proc(t: ^testing.T) {
	shape: Shape
	g := &shape.geometry
	m := &shape.materials
	defer delete(g.vertices)
	defer delete(g.faces)
	defer delete(m.uv)
	append(&g.vertices, [3]f32{1, 1, 1}, [3]f32{2, 1, 1}, [3]f32{3, 1, 2}, [3]f32{3, 2, 1})
	append(&g.faces, [3]int{0, 1, 2}, [3]int{0, 3, 1})
	m.uv = make([][2]f32, 4)
	m.uv[0] = {1, 2}
	m.faces = []int{0, 1}
	transforms: [32][6]f32
	transforms[1] = {2, 0, 0, 3, 0, 0}
	apply_layer_uvs(&shape, transforms)
	testing.expect(t, len(g.vertices) == 5 && len(m.uv) == 5)
	testing.expect(t, m.uv[g.faces[0][0]] == [2]f32{1, 2})
	testing.expect(t, m.uv[g.faces[1][0]] == [2]f32{2, 6})
	testing.expect(t, g.vertices[g.faces[0][0]] == g.vertices[g.faces[1][0]])
}
