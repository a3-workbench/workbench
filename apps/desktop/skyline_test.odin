// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/terrain"
import "core:fmt"
import "core:testing"
import sdl "vendor:sdl3"

@(test)
skyline_preserves_object_ids :: proc(t: ^testing.T) {
	world := terrain.World {
		models  = []string{"bench.p3d", "house_small.p3d", "bridge.p3d"},
		objects = []terrain.Instance{{model = 0}, {model = 2}, {model = 1}, {model = 4}},
	}
	index := skyline_index(&world)
	defer terrain.destroy_index(&index)
	found := terrain.nearby(index, 0, 0, 6000)
	testing.expect(t, len(found) == 2 && found[0] == 1 && found[1] == 2)
}

gpu_check_skyline :: proc(t: ^testing.T, v: ^Preview, r: ^sdl.Renderer, a: Region) {
	saved := desk.prefs.objects
	defer desk.prefs.objects = saved
	desk.prefs.objects = 6
	// Even the point directly under the camera is outside the local pass.
	desk.camera = {
		center   = {3893, 13562},
		distance = 3100,
		pitch    = 1.1,
		yaw      = 0.38,
	}
	perspective(v, r, a)
	if !sdl.RenderPresent(r) || !gpu_settle(v, r, a) {testing.expect(t, false); return}
	fmt.println("Distant structure instances", scenery.drawn)
	testing.expect(t, scenery.drawn > 0 && scenery.gpu.active)
	gpu_capture(t, v, r, a, "skyline.png")
}
