// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "core:math"

// Approximate solar time at a Mediterranean latitude. The mission clock
// stays paused, so sky and shadows stay deterministic between redraws.
Daylight :: struct {
	sun:                     [3]f32,
	cover, fog, rain, drift: f32,
}

daylight :: proc(env: Environment) -> Daylight {
	t := mission.Intel {
		month    = 7,
		day      = 1,
		hour     = 12,
		overcast = 0.22,
	}
	if env.available {t = env.current}
	if environment_open {t = staged_intel}
	angle := (f64(t.hour) - 12 + f64(t.minute) / 60) * math.PI / 12
	day := f64(t.month - 1) * 30.44 + f64(t.day)
	decl := 0.409 * math.sin((day - 81) * 2 * math.PI / 365)
	lat :: 0.663225
	east := -math.sin(angle) * math.cos(decl)
	north := math.sin(decl) * math.cos(lat) - math.cos(angle) * math.cos(decl) * math.sin(lat)
	altitude := math.sin(decl) * math.sin(lat) + math.cos(angle) * math.cos(decl) * math.cos(lat)
	return {
		{f32(east), f32(altitude), f32(north)},
		f32(t.overcast),
		f32(t.fog),
		f32(t.rain),
		f32(angle * t.wind),
	}
}

light_plane :: proc(sun: [3]f32, center: [2]f64, h: f64) -> [2]f32 {
	return(
		[2]f32{f32(center.x), f32(center.y)} -
		[2]f32{sun.x, sun.z} * (f32(h) / max(0.24, sun.y)) \
	)
}
