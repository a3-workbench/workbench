// SPDX-License-Identifier: MPL-2.0
package main

import "core:testing"
import "core:thread"

@(test)
model_stream_lifetime :: proc(t: ^testing.T) {
	s := Scenery {
		stamp = 1,
		cache = make([]Shape, 48),
	}
	defer release_scenery(&s)
	s.gpu_batch.collecting = true
	for _, slot in s.cache {
		for _ in 0 ..< 2 {testing.expect(t, load_shape(&s, slot, "missing.p3d") == nil)}
	}
	q := &s.models
	testing.expect(t, q.count == len(q.jobs) && s.gpu.pending)
	start_models(&s)
	for !thread.is_done(q.worker) {thread.yield()}
	s.stamp += 1
	finish_models(&s)
	testing.expect(t, s.cache[0].attempted && !s.cache[32].attempted && q.worker == nil)
	s.gpu.pending = false
	_ = load_shape(&s, 0, "missing.p3d")
	testing.expect(t, !s.gpu.pending)
	_ = load_shape(&s, 32, "missing.p3d")
	start_models(&s)
	// Simulate closing the world during an outstanding request.
	stop_models(q)
	testing.expect(t, q.worker == nil && !q.opened && q.count == 0)
}

@(test)
model_stream_pressure :: proc(t: ^testing.T) {
	s := Scenery {
		stamp = 5,
		cache = make([]Shape, 2),
		bytes = 128 << 20,
	}
	defer release_scenery(&s)
	s.cache[0] = {
		bytes     = 128 << 20,
		last      = 4,
		attempted = true,
	}
	// The most recently displayed model must survive a burst of incoming assets.
	testing.expect(t, !evict_shapes(&s, 1, true))
	s.gpu_batch.collecting = true
	s.cache[1].denied = 4
	_ = load_shape(&s, 1, "too-large.p3d")
	_ = load_shape(&s, 1, "too-large.p3d")
	testing.expect(t, !s.gpu.pending && s.models.count == 0)
	s.stamp += 2
	testing.expect(t, evict_shapes(&s, 1, true))
	_ = load_shape(&s, 1, "too-large.p3d")
	testing.expect(t, s.gpu.pending && s.models.count == 1)
}
