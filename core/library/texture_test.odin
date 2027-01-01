// SPDX-License-Identifier: MPL-2.0
package library

import "core:fmt"
import "core:os"
import "core:testing"

@(test)
read_small_mip_and_alpha :: proc(t: ^testing.T) {
	dir, err := os.make_directory_temp("", "a3wb-texture-", context.temp_allocator)
	testing.expect(t, err == nil)
	if err != nil {return}
	defer os.remove_all(dir)
	// A tagged DXT1 image with an 8x4 black mip followed by a red 4x4 mip.
	// odinfmt: disable
	dxt1 := []u8{
		1, 255, 'G', 'G', 'A', 'T', 'C', 'G', 'V', 'A', 4, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		8, 0, 4, 0, 16, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		4, 0, 4, 0, 8, 0, 0, 0, 248, 0, 0, 0, 0, 0, 0,
	}
	dxt5 := []u8{5, 255, 0, 0, 4, 0, 4, 0, 16, 0, 0, 45, 100, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0}
	// odinfmt: enable
	testing.expect(t, fixture(fmt.tprintf("%s/a.pbo", dir), "a3/rocks", "red.paa", string(dxt1)))
	testing.expect(t, fixture(fmt.tprintf("%s/b.pbo", dir), "a3/ivy", "leaf.paa", string(dxt5)))
	testing.expect(
		t,
		fixture(fmt.tprintf("%s/c.pbo", dir), "a3/broken", "cut.paa", string(dxt5[:26])),
	)
	idx := open(dir)
	defer destroy(&idx)
	small, ok := read_texture(&idx, "\\A3\\Rocks\\red.PAA", 4)
	defer delete(small.pixels)
	testing.expect(t, ok && small.width == 4 && small.pixels[0] == 255 && small.pixels[3] == 255)
	full, valid := read_texture(&idx, "a3/rocks/red.paa", 128)
	defer delete(full.pixels)
	testing.expect(t, valid && full.width == 8 && full.height == 4 && full.pixels[0] == 0)
	leaf, loaded := read_texture(&idx, "a3/ivy/leaf.paa", 256)
	defer delete(leaf.pixels)
	testing.expect(t, loaded && leaf.pixels[3] == 45)
	for bad in ([]string{"a3/broken/cut.paa", "a3/../rocks/red.paa", "a3/rocks/red.p3d"}) {
		img, found := read_texture(&idx, bad, 128)
		delete(img.pixels)
		testing.expect(t, !found)
	}
}
