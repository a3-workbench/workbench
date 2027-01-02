// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"
import "core:math"
import "core:testing"
import sdl "vendor:sdl3"

@(test)
seabed_camera :: proc(t: ^testing.T) {
	previous := underwater_view
	defer {underwater_view = previous}
	heights := make([]f32, Relief_Cells * Relief_Cells)
	defer delete(heights)
	for y in 0 ..< 40 {
		for x in 0 ..< 40 {heights[y * Relief_Cells + x] = -45}
	}
	area := Region{0, 0, 640, 480}
	cam := Orbit {
		center   = {150, 150},
		distance = 4,
		pitch    = math.PI / 2,
	}
	underwater_view = true
	for pitch in ([3]f64{0.08, 0.72, math.PI / 2}) {
		cam.pitch = pitch
		c, valid := relief_camera(area, heights, cam.center, cam.distance, 0, pitch)
		testing.expect(t, valid && c.altitude < 0 && c.altitude >= -45 + 1.65)
		pt, hit := terrain_hit(area, heights, cam, 320, 240)
		testing.expect(t, hit && pt.y == -45 && abs(pt.z - 150) < 1e-6)
		x, y, shown := relief_project(
			area,
			heights,
			cam.center,
			cam.distance,
			0,
			pitch,
			{pt.x, pt.z},
		)
		testing.expect(t, shown && abs(x - 320) <= 1 && abs(y - 240) <= 1)
	}
	cam.distance = 80
	bottom, found := terrain_hit(area, heights, cam, 320, 240)
	testing.expect(t, found && bottom.y == -45)
	underwater_view = false
	sea, ok := terrain_hit(area, heights, cam, 320, 240)
	testing.expect(t, ok && sea.y == 0)
}

@(test)
submerged_segment :: proc(t: ^testing.T) {
	testing.expect(t, water_path(6, 2, 10) == 0 && water_path(-6, -2, 10) == 10)
	testing.expect(t, water_path(-6, 2, 12) == 9 && water_path(6, -2, 12) == 3)
	pixel := raster.Pixel{180, 180, 180, 255}
	water_light(&pixel, 50)
	testing.expect(t, pixel.r < pixel.g && pixel.g < pixel.b && pixel.a == 255)
}

@(test)
seabed_render :: proc(t: ^testing.T) {
	previous := underwater_view
	defer {underwater_view = previous}
	underwater_view = true
	heights := make([]f32, Relief_Cells * Relief_Cells)
	defer delete(heights)
	for y in 0 ..< 40 {
		for x in 0 ..< 40 {heights[y * Relief_Cells + x] = -45}
	}
	surface := sdl.CreateSurface(160, 120, .RGBA32)
	if surface == nil {testing.expect(t, false); return}
	defer sdl.DestroySurface(surface)
	r := sdl.CreateSoftwareRenderer(surface)
	if r == nil {testing.expect(t, false); return}
	defer sdl.DestroyRenderer(r)
	texture := sdl.CreateTexture(r, .RGBA32, .STATIC, 8, 8)
	if texture == nil {testing.expect(t, false); return}
	defer sdl.DestroyTexture(texture)
	frame: raster.Frame
	defer raster.destroy(&frame)
	if !raster.begin(&frame, 160, 120) {testing.expect(t, false); return}
	ok := relief_draw(
		r,
		{0, 0, 160, 120},
		texture,
		heights,
		{150, 150},
		4,
		0.4,
		math.PI / 2,
		&frame,
	)
	testing.expect(t, ok && sdl.RenderPresent(r))
	testing.expect(t, abs(frame.depth[60 * 160 + 80] - 0.25) < 0.001)
}
