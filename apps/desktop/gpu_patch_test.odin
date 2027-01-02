// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/terrain"
import "core:testing"
import "core:thread"

@(test)
gpu_patch_snapshot_coast :: proc(t: ^testing.T) {
	// A modded world with sub-metre satellite texels and a patch anchored
	// against its eastern edge. The worker must see the pre-edit coastline.
	w := terrain.Window_Source {
		metres = 0.5,
		layout = {0, 0, 128, 2560},
	}
	patch, size := gpu_patch_bounds(&w, {1280, 800})
	testing.expect(t, patch.origin.x == 640 && size == 1280)
	grid := Terrain_Grid{128, 1280, 10}
	heights := make([]f32, grid.side * grid.side)
	defer delete(heights)
	for &h, i in heights {h = f32(i % grid.side) - 90}
	scene: Scenery
	defer gpu_stop_patch(&scene)
	st := &scene.patch_stream
	j := &st.job
	j.storage = context.allocator
	j.window, j.result, j.size = w, patch, size
	gpu_patch_snapshot(j, heights, grid)
	testing.expect(t, len(j.heights) < len(heights))
	reference, ok := terrain.window_image(&w, patch.key, size)
	testing.expect(t, ok)
	defer delete(reference.pixels)
	tone_patch(reference, patch.origin, heights, grid, w.metres)
	st.worker = thread.create_and_start_with_poly_data(j, gpu_read_patch)
	for &h in heights {h = 100}
	gpu_join_patch(st)
	testing.expect(t, st.cached.loaded && st.cached.key == patch.key)
	testing.expect(t, string(reference.pixels) == string(st.cached.image.pixels))
}

@(test)
gpu_patch_altis_limits :: proc(t: ^testing.T) {
	start, size := gpu_patch_bounds(nil, {0, 0})
	testing.expect(t, size == terrain.DETAIL_SIZE && start.origin == [2]f64{})
	edge, _ := gpu_patch_bounds(nil, {terrain.WORLD_SIZE, terrain.WORLD_SIZE})
	testing.expect(
		t,
		edge.origin.x + f64(size) == terrain.WORLD_SIZE && edge.origin.x == edge.origin.y,
	)
	_, invalid := gpu_patch_bounds(nil, {-1, 0})
	testing.expect(t, invalid == 0)
}
