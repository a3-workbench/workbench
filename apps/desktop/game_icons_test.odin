// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "core:os"
import "core:testing"
import sdl "vendor:sdl3"

// Opt-in. Run separately from other viewport tests using an installed Addons directory.
@(test)
installed_game_icons :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if root == "" {return}
	pixels: [64 * 64][4]u8
	surface := sdl.CreateSurfaceFrom(64, 64, .RGBA32, &pixels, 64 * 4)
	testing.expect(t, surface != nil)
	if surface == nil {return}
	defer sdl.DestroySurface(surface)
	r := sdl.CreateSoftwareRenderer(surface)
	testing.expect(t, r != nil)
	if r == nil {return}
	defer sdl.DestroyRenderer(r)
	load_game_icons(r, root)
	defer destroy_game_icons()
	for p in ([]mission.Entity{{kind = "Trigger"}, {kind = "Waypoint", object_type = "SAD"}, {kind = "Marker", object_type = "b_inf"}, {kind = "Marker", object_type = "mil_dot"}, {kind = "Object", object_type = "B_MRAP_01_F"}, {kind = "Object", object_type = "C_man_sport_3_F"}, {kind = "Object", object_type = "Flag_NATO_F"}, {kind = "Marker", object_type = "flag_NATO"}}) {
		sdl.SetRenderDrawColor(r, 0, 0, 0, 0)
		sdl.RenderClear(r)
		testing.expect(t, game_icon(r, p, 32, 32, 48, Gold), p.object_type)
		sdl.RenderPresent(r)
		visible := 0
		for pixel in pixels {if pixel.a > 100 && max(pixel.r, pixel.g, pixel.b) > 64 {visible += 1}}
		testing.expect(t, visible > 16, p.object_type)
	}
	testing.expect_value(t, len(game_icons.textures), 7)
	testing.expect(
		t,
		!game_icon(r, {kind = "Marker", object_type = "flag_unknown_mod"}, 32, 32, 48, Gold),
	)
}
