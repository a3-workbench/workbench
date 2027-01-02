// SPDX-License-Identifier: MPL-2.0
package main

import "core:testing"

@(test)
gpu_cover_preload :: proc(t: ^testing.T) {
	s := Scenery {
		root = "synthetic",
		camera = {center = {512, 512}},
	}
	c := Relief_Camera {
		radius = 180,
		eye = {350, 450},
		grid = {side = 128, step = 8, extent = 1024},
	}
	s.cover.initialized = true
	s.cover.window = {
		cell  = 512,
		size  = 1024,
		valid = true,
	}
	defer destroy_cover(&s.cover)
	defer gpu_stop_cover(&s)

	// A high orbit preloads its target while the current surface stays readable.
	testing.expect(t, gpu_cover(&s, &c))
	j := &s.cover_stream
	testing.expect(t, j.worker != nil && j.borrowed == &s.cover.window && s.gpu.pending)
	testing.expect(t, j.center == [2]f64{504, 504})
	gpu_publish_cover(&s)
	testing.expect(t, s.cover.window.valid && s.gpu.ground.close.width == 0)
	// A missing diffuse map must not trigger a new worker every frame.
	s.gpu.pending = false
	testing.expect(t, gpu_cover(&s, &c) && j.worker == nil && !s.gpu.pending)

	// Near ground, stream around the eye. Shutdown joins an in-flight bake.
	c.radius = 20
	testing.expect(t, gpu_cover(&s, &c))
	testing.expect(t, j.center == [2]f64{360, 456} && j.worker != nil)
	gpu_stop_cover(&s)
	testing.expect(t, j.worker == nil && j.path == "")
}

@(test)
gpu_cover_slots :: proc(t: ^testing.T) {
	s := Scenery {
		cache = make([]Shape, 3),
	}
	defer delete(s.cache)
	defer gpu_free_batch(&s.gpu_batch)
	s.cache[2].gpu_key = 37
	append(&s.gpu_batch.previous, &s.cache[2])
	install_grass(&s, {slot_count = 4})
	testing.expect(t, len(s.cache) == 7 && s.cover.base == 3)
	testing.expect(t, s.gpu_batch.previous[0] == &s.cache[2] && s.cache[2].gpu_key == 37)
}
