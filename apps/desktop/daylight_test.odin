// SPDX-License-Identifier: MPL-2.0
package main

import "core:testing"
import sdl "vendor:sdl3"

@(test)
solar_cycle :: proc(t: ^testing.T) {
	e := Environment {
		available = true,
		current = {month = 6, day = 21, hour = 12},
	}
	testing.expect(t, daylight(e).sun.y > 0.9)
	e.current.hour = 0
	testing.expect(t, daylight(e).sun.y < 0)
	e.current.hour = 8
	morning := daylight(e)
	e.current.hour = 16
	evening := daylight(e)
	testing.expect(t, morning.sun.x > 0 && evening.sun.x < 0)
	testing.expect(
		t,
		light_plane(morning.sun, {}, 10).x < 0 && light_plane(evening.sun, {}, 10).x > 0,
	)
}

gpu_check_lens :: proc(t: ^testing.T, v: ^Preview, r: ^sdl.Renderer, a: Region, expected: u32) {
	desk.placing = 20
	defer desk.placing = 0
	desk.x, desk.y = a.w / 2, a.h / 2
	perspective(v, r, a)
	if !sdl.RenderPresent(r) || !gpu_settle(v, r, a) {testing.expect(t, false); return}
	testing.expect(t, scenery.gpu.lens.id == expected)
	gpu_capture(t, v, r, a, "lens.png")
}

gpu_check_daylight :: proc(t: ^testing.T, v: ^Preview, r: ^sdl.Renderer, a: Region) {
	defer v.scene.env = {}
	v.scene.env = {
		available = true,
		current = {month = 9, day = 20, hour = 17, minute = 40, overcast = 0.41},
	}
	desk.camera = {
		center   = {3893, 13562},
		yaw      = -1.6,
		pitch    = 0.17,
		distance = 105,
	}
	for name, i in ([2]cstring{"sunset.png", "night.png"}) {
		if i == 1 {v.scene.env.current.hour = 23}
		perspective(v, r, a)
		if !sdl.RenderPresent(r) || !gpu_settle(v, r, a) {testing.expect(t, false); return}
		testing.expect(t, scenery.gpu.light.sun.y > 0 if i == 0 else scenery.gpu.light.sun.y < 0)
		gpu_capture(t, v, r, a, name)
	}
}
