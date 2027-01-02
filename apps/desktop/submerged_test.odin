// SPDX-License-Identifier: MPL-2.0
package main
import "../../core/terrain"
import "core:testing"
import sdl "vendor:sdl3"

@(test)
submerged_priority :: proc(t: ^testing.T) {
	w := terrain.World {
		models  = []string{"structures/pier.p3d", "rocks/stone.p3d", "wrecks/trawler.p3d"},
		objects = []terrain.Instance {
			{model = 0, position = {0, -5, 0}},
			{model = 1, position = {0, -12, 0}},
			{model = 2, position = {0, 3, 0}},
			{model = 2, position = {0, -18, 0}},
		},
	}
	sites := submerged_sites(&w)
	defer delete(sites)
	testing.expect(t, len(sites) == 2 && sites[0] == 3 && sites[1] == 0)
}

// Exercise the command against actual WRP placements and verify that a wreck
// survives terrain occlusion and produces selectable pixels in the frame.
check_submerged :: proc(t: ^testing.T, r: ^sdl.Renderer, a: Region) {
	v := Preview{}
	original, mode := desk.camera, desk.mode
	defer {leave_underwater(); desk.camera, desk.mode = original, mode}
	visible := 0
	for _ in 0 ..< min(4, len(scenery.data.sites)) {
		next_submerged(&v)
		testing.expect(t, underwater_view && !map_dirty(v.scene))
		if scenery.site == 0 {break}
		id := u32(scenery.data.sites[scenery.site - 1]) + 1
		perspective(&v, r, a)
		testing.expect(t, sdl.RenderPresent(r))
		for pixel in scenery.canvas.ids {if pixel == id {visible += 1}}
		if visible > 100 {break}
	}
	testing.expect(t, visible > 100, "No submerged structure visible")
}
