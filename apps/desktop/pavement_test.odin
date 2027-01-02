// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/paa"
import "../../core/terrain"
import "core:os"
import "core:testing"

@(test)
paving_coverage :: proc(t: ^testing.T) {
	base := [4]u8{78, 74, 72, 255}
	paint := [4]u8{178, 174, 172, 128}
	triangle := Paving_Face {
		points = {{-1, 0}, {5, 0}, {-1, 6}},
	}
	pixels: [64]u8
	target := paa.Image{4, 4, pixels[:]}
	mask: [16]u8
	for tex in ([2]paa.Image{{1, 1, base[:]}, {1, 1, paint[:]}}) {
		count := pave_triangle(triangle, tex, target, {}, 1, mask[:], 100)
		testing.expect(t, count == 16)
	}
	testing.expect(t, mask[12] == 1 && pixels[48] == 128 && mask[3] == 0)
	testing.expect(t, pave_triangle(triangle, target, target, {12, 32}, 1, nil, 10) == 0)
}

@(test)
installed_pavement :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if root == "" {return}
	d := Terrain_Data {
		archive = library.open(root),
	}
	defer library.destroy(&d.archive)
	d.world, _ = terrain.load_objects(root)
	defer terrain.destroy_world(&d.world)
	index_airfield(&d)
	defer free_airfield(&d.roads.airfield)
	a := &d.roads.airfield
	testing.expect(t, len(a.surfaces[0]) > 100 && len(a.surfaces[1]) > 100 && len(a.aprons) > 100)
	pixels := make([]u8, 256 * 256 * 4)
	defer delete(pixels)
	pave_airfield(a, {256, 256, pixels}, {14472, 16017}, 1, nil)
	filled := 0
	for i := 3; i < len(pixels); i += 4 {if pixels[i] != 0 {filled += 1}}
	testing.expect(t, filled > 5000)
}
