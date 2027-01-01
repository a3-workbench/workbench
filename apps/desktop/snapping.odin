// SPDX-License-Identifier: MPL-2.0
package main

import "core:math"

snap_index: int
snap_steps := [5]f64{1, 5, 10, 0.1, 0.5}
snap_labels := [5]string{"1 m", "5 m", "10 m", "0.1 m", "0.5 m"}

cycle_snap :: proc() {
	snap_index = (snap_index + 1) % len(snap_steps)
	desk.snap = true
}

snap_position :: proc(n: f64) -> f64 {
	step := snap_steps[snap_index]
	return math.round(n / step) * step
}
