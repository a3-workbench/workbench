// SPDX-License-Identifier: MPL-2.0
package terrain

import "core:fmt"
import "core:os"
import "core:testing"

@(private)
TEST_GRID ::
	"\x02\x00\x00\x00\x02\x00\x00\x00" + "\x02\x00\x00\x00\x02\x00\x00\x00\x00\x00\x20\x41"
@(private)
TEST_HEIGHTS :: "\x00\x00\x80\xbf\x00\x00\x00\x00\x00\x00\x80\x3f\x00\x00\x00\x40"
@(private)
TEST_AUX :: "\x15\x00\x00\x00\x00\x11\x00\x00"
@(private)
TEST_TREE :: "\x00\x00\x00\x00\x00"
@(private)
TEST_OPRW ::
	TEST_GRID +
	TEST_TREE +
	TEST_TREE +
	"\x00\x00\x00\x00" +
	TEST_TREE +
	TEST_AUX +
	TEST_AUX +
	"\x21" +
	TEST_HEIGHTS +
	"\x11\x00\x00"

@(test)
heightmap_files :: proc(t: ^testing.T) {
	root, err := os.make_directory_temp("", "heightmap-", context.temp_allocator)
	if err != nil {testing.expect(t, false); return}
	defer os.remove_all(root)
	path := fmt.tprintf("%s/test.wrp", root)
	for source in ([]string{"8WVR" + TEST_GRID + TEST_HEIGHTS, "OPRW\x18\x00\x00\x00" + TEST_OPRW, "OPRW\x19\x00\x00\x00\x01\x00\x00\x00" + TEST_OPRW}) {
		bytes := transmute([]u8)source
		testing.expect(t, os.write_entire_file(path, bytes) == nil)
		grid, reason := load_heightmap(path, "")
		defer delete(grid.samples)
		testing.expect_value(t, reason, "")
		testing.expect(t, grid.side == 2 && grid.size == 20 && len(grid.samples) == 4)
		for h, i in grid.samples {testing.expect_value(t, h, f32(i) - 1)}
		if source[:4] == "OPRW" {
			stream, side, materials := world_stream(bytes)
			testing.expect(t, len(stream) == 20 && side == 2 && materials == 2)
		}
		testing.expect(t, os.write_entire_file(path, bytes[:len(bytes) - 1]) == nil)
		truncated, problem := load_heightmap(path, "")
		defer delete(truncated.samples)
		testing.expect(t, problem != "" && truncated.samples == nil)
	}
}

@(test)
invalid_heightmap_header :: proc(t: ^testing.T) {
	data := [24]u8{}
	copy(data[:], "8WVR" + TEST_GRID)
	for i in 0 ..< len(data) {
		_, start, _ := height_header(data[:i])
		testing.expect(t, start == 0)
	}
	for index in ([]int{0, 4, 8, 12, 16, 23}) {
		bad := data
		bad[index] = 255
		_, start, _ := height_header(bad[:])
		testing.expect(t, start == 0)
	}
	data[14], data[18] = 1, 1
	_, start, _ := height_header(data[:])
	testing.expect(t, start == 0)
}

@(test)
relief_orientation :: proc(t: ^testing.T) {
	h := [4]f32{-80, -90, 50, 90}
	img := relief_image(h[:], 2, 20)
	defer delete(img.pixels)
	testing.expect(t, img.width == 2 && img.height == 2)
	testing.expect(t, img.pixels[1] > img.pixels[2] && img.pixels[9] < img.pixels[10])
	testing.expect(t, relief_image(h[:], 3, 20).pixels == nil)
}
