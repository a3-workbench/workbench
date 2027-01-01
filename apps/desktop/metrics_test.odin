// SPDX-License-Identifier: MPL-2.0
package main

import "core:testing"
import sdl "vendor:sdl3"

@(test)
process_meter_and_grip :: proc(t: ^testing.T) {
	m: Process_Meter
	sample_meter(&m)
	testing.expect(t, m.started && m.valid && m.memory > 0 && !m.measured)
	g := Grip {
		left   = 620,
		top    = 580,
		right  = 640,
		bottom = 600,
	}
	for p in ([3]sdl.Point{{619, 599}, {639, 579}, {640, 600}}) {
		point := p
		testing.expect(t, grip_hit(nil, &point, &g) == .NORMAL)
	}
	corner := sdl.Point{639, 599}
	testing.expect(t, grip_hit(nil, &corner, &g) == .RESIZE_BOTTOMRIGHT)
}
