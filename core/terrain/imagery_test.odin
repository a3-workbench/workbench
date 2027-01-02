// SPDX-License-Identifier: MPL-2.0
package terrain

import "core:os"
import "core:testing"

@(test)
satellite_bounds :: proc(t: ^testing.T) {
	testing.expect(t, satellite_sibling("map_demo", "map_demo_data_layers_01_00.pbo"))
	for name in ([]string{"map_demo2_layers.pbo", "map_demo_layers_00_00_extra.pbo", "map_demo.pbo", "map_demo_layers_aa_bb.pbo"}) {
		testing.expect(t, !satellite_sibling("map_demo", name))
	}
	set := Satellite_Set {
		side = 1024,
		grid = 13,
		uv   = {1.0 / 1024, 12.0 / 1024, 12.51171875},
	}
	resize(&set.tiles, 169)
	defer delete(set.tiles)
	m, ok := satellite_layout(set, 12800)
	testing.expect(t, ok && m == Mosaic{2, 3, 250, 3200})
	_, wrong := satellite_layout(set, 12000)
	testing.expect(t, !wrong)
	resize(&set.tiles, 168)
	_, incomplete := satellite_layout(set, 12800)
	testing.expect(t, !incomplete)
}

@(test)
satellite_trim :: proc(t: ^testing.T) {
	out := new_ocean(9)
	defer delete(out.pixels)
	tile := new_ocean(8)
	defer delete(tile.pixels)
	tile.pixels[(8 + 1) * 4] = 99
	tile.pixels[(3 * 8 + 3) * 4] = 55
	copy_satellite(out, tile, {0, 1, 6, 9}, 1, 1)
	testing.expect(t, out.pixels[(6 * 9 + 6) * 4] == 99 && out.pixels[80 * 4] == 55)
	testing.expect(t, out.pixels[59 * 4] == 77)
}

@(test)
installed_satellite :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_IMAGERY", context.temp_allocator)
	if root == "" {return}
	entries := []struct {
		path, entry: string,
		size:        f64,
		width:       int,
	} {
		{"/game/Expansion/Addons/map_tanoabuka.pbo", "Tanoa.wrp", 15360, 3840},
		{"/game/Argo/Addons/map_malden.pbo", "malden.wrp", 12800, 3200},
		{"/game/Enoch/Addons/map_enoch.pbo", "enoch.wrp", 12800, 3840},
		{"/mods/1128256978/Addons/chernarusredux.pbo", "ChernarusRedux.wrp", 16384, 4096},
		{
			"/mods/2764740492/addons/Cytech_Underground_Terrain.pbo",
			"cytech_underground_terrain.wrp",
			8192,
			4096,
		},
		{"/mods/3078351739/addons/kunduz_river.pbo", "kunduz_valley.wrp", 10240, 2560},
	}
	for w in entries {
		img, err := load_imagery(w.path, w.entry, w.size)
		defer delete(img.pixels)
		testing.expect_value(t, err, "")
		testing.expect(t, img.width == w.width, w.entry)
	}
}

@(test)
satellite_material_bounds :: proc(t: ^testing.T) {
	// Minimal transform tags, one pixel of padding per 32-pixel tile.
	zero :: "\x02\x00\x00\x00\x00"
	step :: "\x01\x00\x00\x00\x3d"
	data :=
		"\x00raPworldPos\x00\x00uvTransform\x00aside\x00\x03" +
		step +
		zero +
		zero +
		"up\x00\x03" +
		zero +
		zero +
		step +
		"pos\x00\x03" +
		step +
		"\x01\x00\x00\x78\x3f"
	for i in 0 ..< len(data) {
		testing.expect(t, satellite_transform(transmute([]u8)data[:i]) == {})
	}
	uv := satellite_transform(transmute([]u8)data)
	testing.expect(t, uv == Satellite_Transform{1.0 / 32, 1.0 / 32, 31.0 / 32})
	set := Satellite_Set {
		side = 32,
		grid = 1,
		uv   = uv,
	}
	resize(&set.tiles, 1)
	defer delete(set.tiles)
	m, ok := satellite_layout(set, 30)
	testing.expect(t, ok && m == Mosaic{0, 1, 30, 30})
}
