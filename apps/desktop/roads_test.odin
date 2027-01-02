// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/paa"
import "../../core/terrain"
import "core:fmt"
import "core:os"
import "core:testing"

@(test)
road_windows :: proc(t: ^testing.T) {
	layer: Road_Layer
	layer.data.types[1].width = 2
	layer.paint[1] = {1, 1, []u8{100, 90, 80, 255}}
	append(&layer.data.links, terrain.Road_Link{{0, 2}, {6, 2}, 0, 6, 1})
	append(&layer.data.links, terrain.Road_Link{{6, 2}, {6, 7}, 6, 5, 1})
	defer delete(layer.data.links)
	mask: [64]u8
	pixels: [256]u8
	img := paa.Image{8, 8, pixels[:]}
	paint_roads(&layer, img, {}, 1, mask[:])
	testing.expect(t, mask[6 * 8 + 1] == 1 && mask[5 * 8 + 5] == 1 && mask[1 * 8 + 6] == 1)
	testing.expect(t, mask[1 * 8 + 1] == 0 && pixels[4 * (6 * 8 + 1)] == 100)
}

@(test)
installed_roads :: proc(t: ^testing.T) {
	path := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if path == "" {return}
	d := Terrain_Data {
		path    = path,
		archive = library.open(path),
	}
	defer library.destroy(&d.archive)
	load_road_layer(&d)
	defer free_roads(&d.roads)
	count := len(d.roads.data.links)
	fmt.println("Road segments", count)
	testing.expect(t, count > 1000)
	pixels := make([]u8, 512 * 512 * 4)
	defer delete(pixels)
	paint_roads(&d.roads, {512, 512, pixels}, {3600, 13300}, 1)
	visible := 0
	for i in 0 ..< 512 * 512 {if pixels[4 * i + 3] > 127 {visible += 1}}
	fmt.println("Road coverage in Kavala", visible)
	testing.expect(t, visible > 5000)
}
