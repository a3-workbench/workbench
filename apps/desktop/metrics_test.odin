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

@(test)
frame_rate_on_demand :: proc(t: ^testing.T) {
	m: Frame_Meter
	testing.expect(t, frame_idle(&m, 0))
	for i in 0 ..= 30 {record_frame(&m, u64(i) * 1_000_000_000 / 60)}
	testing.expect(t, m.fps == 60 && !frame_idle(&m, 510_000_000))
	// Count full intervals even when the redraws arrive at irregular times.
	for stamp in ([3]u64{550_000_000, 750_000_000, 1_100_000_000}) {record_frame(&m, stamp)}
	testing.expect(t, m.fps == 5)
	testing.expect(t, frame_idle(&m, 1_600_000_000))
	record_frame(&m, 2_100_000_000)
	testing.expect(t, m.fps == 0 && m.intervals == 0)
	for i in 1 ..= 60 {record_frame(&m, 2_100_000_000 + u64(i) * 1_000_000_000 / 120)}
	testing.expect(t, m.fps == 120)
	record_frame(&m, 0)
	testing.expect(t, m.fps == 0 && m.last == 0)
}
