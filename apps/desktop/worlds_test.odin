// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"
import sdl "vendor:sdl3"

// Check a complete world change, camera pick, and scenery cache under the
// software renderer. No personal mission data or running game required.
@(test)
installed_islands :: proc(t: ^testing.T) {
	root := os.get_env("A3WB_TEST_WORLDS", context.temp_allocator)
	if root == "" {return}
	names := os.get_env("A3WB_TEST_WORLD_NAMES", context.temp_allocator)
	if names == "" {names = "Stratis Malden Enoch Tanoa VR"}
	pixels := make([][640]u32, 480)
	defer delete(pixels)
	surface := sdl.CreateSurfaceFrom(640, 480, .RGBA32, raw_data(pixels), 640 * 4)
	if surface == nil {testing.expect(t, false); return}
	defer sdl.DestroySurface(surface)
	r := sdl.CreateSoftwareRenderer(surface)
	if r == nil {testing.expect(t, false); return}
	defer sdl.DestroyRenderer(r)
	scenery.root = root
	defer {clear_island(); release_scenery(&scenery); desk.camera = {}; desk.mode = .Map_View}
	for name in strings.fields(names, context.temp_allocator) {
		if strings.equal_fold(name, "Altis") {continue}
		v := Preview {
			path = fmt.tprintf("Survey.%s/mission.sqm", name),
		}
		prepare_island(&v, r, true)
		island := island_map(&v)
		if island.atlas == nil {testing.expect(t, false, name); continue}
		testing.expect(t, island.size > 0 && island.size == active_grid().extent)
		a := Region{0, 0, 640, 480}
		center := [2]f64{island.size / 2, island.size / 2}
		desk.camera = {
			center   = center,
			distance = 180,
			pitch    = 1.3,
			yaw      = 0.4,
		}
		p, valid := terrain_hit(a, active_heights(), desk.camera, 320, 240)
		testing.expect(t, valid && abs(p.x - center.x) < 0.01 && abs(p.z - center.y) < 0.01, name)
		_ = scene_available(&scenery)
		finish_scenery(&scenery)
		perspective(&v, r, a)
		testing.expect(t, sdl.RenderPresent(r) && scenery.ready, name)
		// A water-only view may be uniform. It must still replace the clear color.
		testing.expect(t, pixels[240][320] & 0xffffff != 0x3d2f1b, name)
		if island_cache.window.metres > 0 {
			testing.expect(
				t,
				scenery.patch.image.width > 0 && scenery.patch.image.width <= 1280,
				name,
			)
			testing.expect_value(t, scenery.patch.metres, island_cache.window.metres)
		}
		fmt.eprintln(
			name,
			island.size,
			active_grid().side,
			v.status,
			len(scenery.data.world.objects),
			scenery.drawn,
		)
		if strings.equal_fold(name, "Tanoa") {check_field(t, &v, r, a)}
	}
}

// Use a known grassy field on Tanoa. Compare complete rendered frames at
// the same camera position, including the empty space between plants.
check_field :: proc(t: ^testing.T, v: ^Preview, r: ^sdl.Renderer, a: Region) {
	old := grass_enabled
	defer {grass_enabled = old; scenery.ready = false}
	desk.camera.distance = 10
	desk.camera.pitch = 0.30
	grass_enabled = false
	scenery.ready = false
	perspective(v, r, a)
	testing.expect(t, sdl.RenderPresent(r))
	bare := scenery.faces
	view_command(v, .Grass)
	perspective(v, r, a)
	testing.expect(t, sdl.RenderPresent(r))
	testing.expect(
		t,
		scenery.faces > bare && scenery.cover.definitions.slot_count > 0 && !map_dirty(v.scene),
	)
	fmt.eprintln("Tanoa ground cover", scenery.faces - bare, "faces")
}
