// SPDX-License-Identifier: MPL-2.0
package terrain

import "../paa"
import "../pbo"
import "core:fmt"
import "core:os"

STRATIS_SIZE :: 8192
STRATIS_SIDE :: 2048

// The Stratis materials use 1024px tiles with 16px
// overlap at each edge. Removing both borders leaves 992 usable pixels.
load_stratis :: proc(addons: string) -> (paa.Image, string) {
	cell :: 992
	grid :: 8
	lod :: 1
	path := fmt.tprintf("%s/map_stratis_data_layers.pbo", addons)
	image := new_ocean((grid * cell) >> lod)
	count, err := read_archive(path, image, lod, -1, -1, cell, grid)
	if count != grid * grid || err != "" {
		delete(image.pixels)
		if err != "" {return {}, err}
		return {}, "missing Stratis satellite tiles"
	}
	return image, ""
}

load_stratis_heights :: proc(addons: string) -> ([]f32, string) {
	path := fmt.tprintf("%s/map_stratis.pbo", addons)
	index, err := pbo.open(path)
	if err != "" {return nil, err}
	defer pbo.destroy(&index)
	file, problem := os.open(path)
	if problem != nil {return nil, "cannot open map_stratis.pbo"}
	defer os.close(file)
	for entry in index.entries {
		if entry.name ==
		   "Stratis.wrp" {return read_heights(file, entry, {256, STRATIS_SIDE, 0x42000000})}
	}
	return nil, "Stratis.wrp not found"
}
