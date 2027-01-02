// SPDX-License-Identifier: MPL-2.0
package terrain
import "core:fmt"
import "core:os"
import "core:testing"

@(test)
surface_slots :: proc(t: ^testing.T) {
	x, y, mask := surface_leaf("P_007-036_L01_N_L05_L10_L15.rvmat")
	testing.expect(t, x == 7 && y == 36 && mask == 29)
	_, _, bad := surface_leaf("P_007-036_L01_N_L05_L10_L15_L16.rvmat")
	testing.expect(t, bad < 0)
	tile: Surface_Tile
	defer free_surface_tile(&tile)
	source := "\x00raPtexture\x00S_007_036_lco.paa\x00texture\x00dir\\rock_co.paa\x00texture\x00Grass_CO.paa\x00"
	surface_names(&tile, transmute([]u8)source, mask)
	testing.expect(
		t,
		tile.names[0] == "rock_co" && tile.names[1] == "" && tile.names[2] == "grass_co",
	)
}

@(test)
surface_mask :: proc(t: ^testing.T) {
	w := Surface_Window {
		valid = true,
		size  = 100,
		cell  = 100,
		scale = 0.01,
	}
	pixels := [16]u8{255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 0, 0, 255, 0}
	w.tiles[0].mask = {2, 2, pixels[:]}
	w.tiles[0].names = {"a", "b", "c", "d", "e"}
	testing.expect(t, surface_at(&w, {10, 90}) == "b" && surface_at(&w, {90, 90}) == "c")
	testing.expect(t, surface_at(&w, {10, 10}) == "d" && surface_at(&w, {90, 10}) == "e")
	testing.expect(t, surface_at(&w, {-1, 90}) == "")
}

@(test)
surface_installed :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if root == "" {return}
	w: Surface_Window
	defer destroy_surfaces(&w)
	path := fmt.tprintf("%s/map_altis.pbo", root)
	for center, i in ([3][2]f64{{3500, 13200}, {1300, 22800}, {14300, 16100}}) {
		ready := prepare_surfaces(&w, path, "Altis.wrp", 30720, center)
		testing.expect(t, ready && w.cell == 480)
		expected := [3]string{"gdt_concrete_co", "gdt_seabed_co", "gdt_dry_grass_co"}
		count := 0
		for y in -20 ..< 20 {
			for x in -20 ..< 20 {
				pos := center + [2]f64{f64(x) * 10, f64(y) * 10}
				if surface_at(&w, pos) == expected[i] {count += 1}
			}
		}
		testing.expect(t, count > 20, expected[i])
	}
}

@(test)
surface_alpha_conventions :: proc(t: ^testing.T) {
	pixels := [8]u8{0, 0, 0, 128, 255, 0, 0, 255}
	normalise_surface_alpha({2, 1, pixels[:]})
	testing.expect(t, pixels == [8]u8{0, 0, 0, 255, 255, 0, 0, 0})
	normalise_surface_alpha({2, 1, pixels[:]})
	testing.expect(t, pixels[3] == 255 && pixels[7] == 0)
}
