// SPDX-License-Identifier: MPL-2.0
package main

import "core:math"
import "core:strings"
import "core:testing"

@(test)
eden_orientation :: proc(t: ^testing.T) {
	pose := placement_pose({angles = {0, math.PI / 2, 0}, position = {1, 2, 3}})
	testing.expect(t, abs(pose[2].x - 1) < 0.0001 && abs(pose[0].z + 1) < 0.0001)
	testing.expect(t, pose[3] == [3]f32{1, 2, 3} && sensible_basis(pose))
}

@(test)
placement_stream_lod :: proc(t: ^testing.T) {
	s := Scenery {
		stamp = 1,
		cache = make([]Shape, len(catalogue) + 2),
	}
	defer release_scenery(&s)
	s.gpu_batch.collecting = true
	append(&s.data.archive.paths, strings.clone("test.p3d"))
	fine, coarse := &s.cache[len(catalogue)], &s.cache[len(catalogue) + 1]
	fine.attempted = true
	fine.bytes = 1
	p := Placed_Model {
		entity = 2,
	}
	resident, low := placed_shape(&s, p, 150, 100)
	testing.expect(t, resident == fine && !low)
	testing.expect(t, s.models.count == 1 && s.models.jobs[0].compact)
	s.stamp += 1
	coarse.attempted = true
	coarse.bytes = 1
	resident, low = placed_shape(&s, p, 150, 100)
	testing.expect(t, resident == coarse && low)
	s.camera.section = Mission_Bit | 2
	resident, low = placed_shape(&s, p, 150, 100)
	testing.expect(t, resident == fine && !low)
}
