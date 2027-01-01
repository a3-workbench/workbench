// SPDX-License-Identifier: MPL-2.0
package main

import "core:math"
import "core:testing"

@(test)
raycast_patch_roots :: proc(t: ^testing.T) {
	// The diagonal through this saddle reaches exactly five metres.
	// A fixed-step sampler can skip the tangent or choose the second crossing.
	samples: [Relief_Cells + 2]f32
	samples[1], samples[Relief_Cells] = 10, 10
	ray := Terrain_Ray {
		step   = {7.5, 7.5},
		height = 5,
	}
	depth, hit := ray_patch(samples[:], ray, {0, 0}, 0, 1)
	testing.expect(t, hit && abs(depth - 0.5) < 1e-10)
	ray.height = 3.75
	depth, hit = ray_patch(samples[:], ray, {0, 0}, 0, 1)
	testing.expect(t, hit && abs(depth - 0.25) < 1e-10)
	ray.height = 5.00001
	_, hit = ray_patch(samples[:], ray, {0, 0}, 0, 1)
	testing.expect(t, !hit)
}

@(test)
raycast_cursor_and_bounds :: proc(t: ^testing.T) {
	heights := make([]f32, Relief_Cells * Relief_Cells)
	defer delete(heights)
	viewport := Region{250, 70, 800, 500}
	cam := Orbit {
		center   = {15000, 15000},
		distance = 300,
		yaw      = 0.7,
		pitch    = 0.85,
	}
	// A planar ramp, rising 1 metre east and 2 north per 7.5 metre cell.
	for y in 1950 ..< 2051 {
		for x in 1950 ..< 2051 {heights[y * Relief_Cells + x] = f32(180 + (x - 2000) + 2 * (y - 2000))}
	}
	for yaw in ([]f64{0, 0.71, math.PI / 2, math.PI, 4.7}) {
		cam.yaw = yaw
		p, ok := terrain_hit(viewport, heights, cam, 650, 320)
		testing.expect(
			t,
			ok && abs(p.x - 15000) < 1e-6 && abs(p.z - 15000) < 1e-6 && abs(p.y - 180) < 1e-6,
		)
		off, found := terrain_hit(viewport, heights, cam, 710, 365)
		testing.expect(
			t,
			found && abs(off.y - (180 + (off.x - 15000) / 7.5 + 2 * (off.z - 15000) / 7.5)) < 1e-6,
		)
		x, y, visible := relief_project(
			viewport,
			heights,
			cam.center,
			cam.distance,
			cam.yaw,
			cam.pitch,
			{off.x, off.z},
		)
		testing.expect(t, visible && abs(x - 710) <= 1 && abs(y - 365) <= 1)
	}
	cam.center = {75, 75}
	cam.pitch = math.PI / 2
	heights[10 * Relief_Cells + 10] = -25
	sea, water := terrain_hit(viewport, heights, cam, 650, 320)
	testing.expect(t, water && sea.y == 0 && abs(sea.x - 75) < 1e-6 && abs(sea.z - 75) < 1e-6)
	_, outside := terrain_hit(viewport, heights, cam, 249, 320)
	testing.expect(t, !outside)
	_, empty := terrain_hit(viewport, nil, cam, 650, 320)
	testing.expect(t, !empty)
	cam.yaw = 0
	_, off_map := terrain_hit(viewport, heights, cam, 250, 320)
	testing.expect(t, !off_map)
	cam.pitch = 0.2
	_, sky := terrain_hit(viewport, heights, cam, 650, 71)
	testing.expect(t, !sky)
	// The eye is outside the map here. The centre ray enters and hits water.
	_, from_outside := terrain_hit(viewport, heights, cam, 650, 320)
	testing.expect(t, from_outside)

	// An upward ray still hits the nearer of two ridges.
	heights[4], heights[7] = 20, 40
	ray := Terrain_Ray {
		origin = {0, 0},
		step   = {1, 0},
		height = 5,
		rise   = 0.05,
	}
	ridge, first := trace_terrain(heights, ray)
	testing.expect(t, first && ridge.x > 22.5 && ridge.x < 30)
	testing.expect(t, abs(ridge.y - (5 + 0.05 * ridge.x)) < 1e-7)

	// The last cell extends past the last sample, which is repeated.
	heights[len(heights) - 1] = 11
	ray = Terrain_Ray {
		origin = {30719, 30719},
		height = 20,
		rise   = -1,
	}
	edge, hit := trace_terrain(heights, ray)
	testing.expect(t, hit && edge.y == 11)
}
