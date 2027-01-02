// SPDX-License-Identifier: MPL-2.0
package main

import "core:math"
import "core:testing"
import sdl "vendor:sdl3"

@(test)
relief_rotated_water :: proc(t: ^testing.T) {
	// A sharp meridian on flat terrain projects diagonally across the view.
	// Check samples outside the two-pixel rasterization tolerance.
	side :: 448
	output := make([][side]u32, side)
	defer delete(output)
	surface := sdl.CreateSurfaceFrom(side, side, .RGBA32, raw_data(output), side * 4)
	testing.expect(t, surface != nil)
	defer sdl.DestroySurface(surface)
	r := sdl.CreateSoftwareRenderer(surface)
	testing.expect(t, r != nil)
	defer sdl.DestroyRenderer(r)
	texture := sdl.CreateTexture(r, .RGBA32, .STATIC, 1024, 1024)
	testing.expect(t, texture != nil)
	defer sdl.DestroyTexture(texture)
	pixels := make([]u32, 1024 * 1024)
	defer delete(pixels)
	for &pixel, i in pixels {
		pixel = i % 1024 >= 512 ? 0xffffffff : 0xff000000
	}
	testing.expect(t, sdl.UpdateTexture(texture, nil, raw_data(pixels), 4096))
	heights := make([]f32, Relief_Cells * Relief_Cells)
	defer delete(heights)
	testing.expect(
		t,
		relief_draw(
			r,
			{0, 0, side, side},
			texture,
			heights,
			{15360, 15360},
			16000,
			math.PI / 4,
			math.PI / 2,
		),
	)
	testing.expect(t, sdl.RenderPresent(r))
	errors := 0
	for row, y in output {
		for color, x in row {
			if abs(x - y) <= 2 {continue}
			if color != (x > y ? u32(0xffffffff) : u32(0xff000000)) {errors += 1}
		}
	}
	testing.expect_value(t, errors, 0)
}

@(test)
room_height_camera :: proc(t: ^testing.T) {
	heights := make([]f32, Relief_Cells * Relief_Cells)
	defer delete(heights)
	a := Region{0, 0, 800, 600}
	orbit := Orbit {
		center   = {600, 700},
		distance = 6,
		yaw      = 0.6,
		pitch    = 0.08,
	}
	c, ok := relief_camera(a, heights, orbit.center, orbit.distance, orbit.yaw, orbit.pitch)
	testing.expect(t, ok && abs(c.altitude - 1.65) < 0.001)
	hit, valid := terrain_hit(a, heights, orbit, 400, 300)
	testing.expect(t, valid && abs(hit.x - 600) < 0.01 && abs(hit.z - 700) < 0.01)
}
