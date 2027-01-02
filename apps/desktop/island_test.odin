// SPDX-License-Identifier: MPL-2.0
package main

import "core:os"
import "core:testing"
import sdl "vendor:sdl3"

@(test)
island_paths :: proc(t: ^testing.T) {
	for path in ([]string{"Op.Stratis/mission.sqm", "dir/A.B.STRATIS/mission-edit-1.sqm"}) {
		testing.expect(t, is_stratis(path))
	}
	for path in ([]string{"Op.Stratis/foo/mission.sqm", "Op.Stratis.bak/mission.sqm", "Op.Altis/mission.sqm", "mission.sqm"}) {
		testing.expect(t, !is_stratis(path))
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
	defer {clear_stratis(); scenery.root = old}
	v := Preview {
		path = "Test.Stratis/mission.sqm",
		scene = {stratis = true},
	}
	prepare_stratis(&v, r)
	island := island_map(&v)
	if island.atlas == nil {testing.expect(t, false, v.status); return}
	prepare_stratis(&v, r)
	testing.expect(t, island.atlas == stratis_cache.atlas)
	testing.expect(t, island.size == 8192 && !altis(&v))
	height, ok := map_elevation(&v, 4096, 4096)
	testing.expect(t, ok && height > 0)
	for edge in ([]f64{0, 8192}) {
		seabed, readable := terrain_height(&v, edge, edge)
		testing.expect(t, readable && seabed < 0)
		level, valid := map_elevation(&v, edge, edge)
		testing.expect(t, valid && level == 0)
	}
	_, outside := map_elevation(&v, 8193, 0)
	testing.expect(t, !outside)
	mini := mini_layout(&v)
	testing.expect(t, mini.world && mini.center == [2]f64{4096, 4096})
	ground(r, island, {0, 0, 768, 768}, {4096, 4096}, 768.0 / 8192, true)
	testing.expect(t, sdl.RenderPresent(r))
	v.scene.stratis = false
	v.path = "Test.VR/mission.sqm"
	prepare_stratis(&v, r)
	testing.expect(
		t,
		island_map(&v).atlas == nil && stratis_cache.atlas == nil && stratis_cache.heights == nil,
	)
}
