// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/mesh"
import "../../core/odol"
import "../../core/paa"
import "core:strings"

// Meshes borrow an immutable decoded mip until their last reference drops.
// The entry owns its key because material paths die with individual meshes.
Surface_Image :: struct {
	key:    string,
	image:  paa.Image,
	refs:   int,
	cutout: bool,
}

free_shape :: proc(s: ^Scenery, shape: ^Shape) {
	gpu_free_mesh(shape)
	for image, i in shape.textures {
		if len(image.pixels) == 0 {continue}
		path := shape.materials.paths[i]
		entry := s.images[path]
		entry.refs -= 1
		if entry.refs == 0 {
			delete_key(&s.images, path)
			s.bytes -= len(image.pixels)
			delete(image.pixels)
			delete(entry.key)
		} else {s.images[entry.key] = entry}
	}
	mesh.destroy(&shape.geometry)
	odol.destroy_materials(&shape.materials)
	delete(shape.textures)
	shape^ = {}
}

bind_textures :: proc(s: ^Scenery, shape: ^Shape, texture: int) -> int {
	m := shape.materials
	if len(m.uv) != len(shape.geometry.vertices) || len(m.faces) != len(shape.geometry.faces) {
		odol.destroy_materials(&shape.materials)
		return 0
	}
	sizes := [3]int{256, 512, 128}
	total := len(m.uv) * 8 + len(m.faces) * size_of(int)
	shape.textures = make([]paa.Image, min(32, len(m.paths)))
	used := 0
	for &image, i in shape.textures {
		if used >= 16 << 20 {break}
		path := m.paths[i]
		entry, cached := s.images[path]
		if !cached {
			decoded, found := library.read_texture(&s.data.archive, path, sizes[texture])
			if !found {continue}
			entry.key = strings.clone(path)
			entry.image = decoded
			entry.cutout = prepare_texture(decoded, path)
			s.bytes += len(decoded.pixels)
		}
		entry.refs += 1
		s.images[entry.key] = entry
		image = entry.image
		used += len(image.pixels)
		shape.cutouts[i] = entry.cutout
	}
	capacity := cap(shape.geometry.vertices)
	bind_sections(s, shape)
	total += (cap(shape.geometry.vertices) - capacity) * size_of(mesh.Point)
	total += (len(shape.materials.uv) - len(m.uv)) * 8
	return total
}

// CO is opaque colour. CS uses alpha for specular strength. Neither
// channel should punch holes through floors or bark during depth testing.
prepare_texture :: proc(img: paa.Image, path: string) -> bool {
	if strings.has_suffix(path, "_cs.paa") ||
	   (strings.has_suffix(path, "_co.paa") && !carrier_decal(path)) {
		for i := 3; i < len(img.pixels); i += 4 {img.pixels[i] = 255}
		return false
	}
	cutout := false
	leaves := strings.has_suffix(path, "_ca.paa") && plant_asset(path)
	for i := 3; i < len(img.pixels); i += 4 {
		if img.pixels[i] < 100 {cutout = true}
		// Preserve branch coverage in low-resolution foliage atlases.
		if leaves {img.pixels[i] = u8(min(255, int(img.pixels[i]) * 5 / 4))}
	}
	return cutout
}

tree_model :: proc(path: string) -> bool {
	return strings.contains(path, "\\tree\\") || strings.contains(path, "\\trees\\")
}

plant_asset :: proc(path: string) -> bool {
	return(
		strings.contains(path, "plants") ||
		strings.contains(path, "vegetation") ||
		tree_model(path) \
	)
}

// Leaf cards contain baked shading. Keep a small directional component so
// intersecting cards in the same crown have similar exposure.
canopy_light :: proc(light: f32) -> f32 {
	return 0.75 + 0.26 * light
}
