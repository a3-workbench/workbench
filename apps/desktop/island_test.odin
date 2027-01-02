// SPDX-License-Identifier: MPL-2.0
package main

import "core:os"
import "core:strings"
import "core:testing"
import sdl "vendor:sdl3"

@(test)
island_paths :: proc(t: ^testing.T) {
	for path in ([]string{"Op.Stratis/mission.sqm", "dir/A.B.STRATIS/mission-edit-1.sqm"}) {
		testing.expect(t, strings.equal_fold(world_name(path), "Stratis"))
	}
	for path in ([]string{"Op.Stratis/foo/mission.sqm", "Op.Stratis.bak/mission.sqm", "Op.Altis/mission.sqm", "mission.sqm"}) {
		testing.expect(t, !strings.equal_fold(world_name(path), "Stratis"))
	}
}

@(test)
stratis_map :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_STRATIS", context.temp_allocator)
	if root == "" {return}
	surface := sdl.CreateSurface(768, 768, .RGBA32)
	if surface == nil {testing.expect(t, false); return}
	defer sdl.DestroySurface(surface)
	r := sdl.CreateSoftwareRenderer(surface)
	if r == nil {testing.expect(t, false); return}
	defer sdl.DestroyRenderer(r)
	old := scenery.root
	scenery.root = root
	defer {clear_island(); release_scenery(&scenery); scenery.root = old}
	v := Preview {
		path = "Test.Stratis/mission.sqm",
	}
	prepare_island(&v, r, true)
	island := island_map(&v)
	if island.atlas == nil {testing.expect(t, false, v.status); return}
	prepare_island(&v, r, true)
	testing.expect(t, island.atlas == island_cache.atlas)
	testing.expect(t, island.size == 8192 && !altis(&v))
	height, ok := map_elevation(&v, 4096, 4096)
	testing.expect(t, ok && height > 0)
	for edge in ([]f64{0, 8192}) {
		seabed, readable := terrain_height(&v, edge, edge)
		testing.expect(t, readable && seabed < 0)
		level, valid := map_elevation(&v, edge, edge)
		testing.expect(t, valid && level == 0)
		before := map_dirty(v.scene)
		view_command(&v, .Underwater)
		below, submerged := map_elevation(&v, edge, edge)
		testing.expect(t, submerged && below == seabed)
		view_command(&v, .Underwater)
		view_command(&v, .Grass)
		view_command(&v, .Grass)
		testing.expect(t, !underwater_view && map_dirty(v.scene) == before)
		desk.mode = .Map_View
		desk.camera = {}
	}
	_, outside := map_elevation(&v, 8193, 0)
	testing.expect(t, !outside)
	mini := mini_layout(&v)
	testing.expect(t, mini.world && mini.center == [2]f64{4096, 4096})
	ground(r, island, {0, 0, 768, 768}, {4096, 4096}, 768.0 / 8192, true)
	testing.expect(t, sdl.RenderPresent(r))
	cam := Orbit {
		center   = {4096, 4096},
		distance = 450,
		yaw      = 0.3,
		pitch    = 1,
	}
	frame := Region{0, 0, 768, 768}
	point, picked := terrain_hit(frame, active_heights(), cam, 384, 384)
	testing.expect(t, picked && abs(point.x - 4096) < 0.001 && abs(point.z - 4096) < 0.001)
	testing.expect(
		t,
		relief_draw(
			r,
			frame,
			island.atlas,
			active_heights(),
			cam.center,
			cam.distance,
			cam.yaw,
			cam.pitch,
		),
	)

	v.path = "Test.Altis/mission.sqm"
	prepare_island(&v, r, true)
	testing.expect(
		t,
		island_map(&v).atlas == nil && island_cache.atlas == nil && island_cache.heights == nil,
	)
}
