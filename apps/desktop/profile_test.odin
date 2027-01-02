// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:os"
import sdl "vendor:sdl3"

// Opt-in and isolated. Keep test allocations and driver setup outside timing.
profile_views :: proc(v: ^Preview, r: ^sdl.Renderer, a: Region) {
	if os.get_env("A3WB_PROFILE", context.temp_allocator) != "1" {return}
	original := desk.camera
	defer desk.camera = original
	for phase, j in ([3]string{"cold", "static", "orbit"}) {
		if j == 0 && scenery.gpu.active {continue}
		counts := [3]int{1, 30, 12}; count := counts[j]
		cpu, ok := process_ns()
		start := sdl.GetTicksNS()
		for i in 0 ..< count {
			if j == 2 {desk.camera.yaw = original.yaw + 0.01 * f64(i + 1)}
			perspective(v, r, a)
			_ = sdl.RenderPresent(r)
		}
		elapsed := sdl.GetTicksNS() - start
		stop, valid := process_ns()
		ms := 1e6 * f64(count)
		fmt.printf(
			"%s   wall %.2f ms/frame   CPU %.2f ms/frame   resident %.1f MiB   mesh cache %.1f MiB\n",
			phase,
			f64(elapsed) / ms,
			f64(stop - cpu) / ms if ok && valid else 0,
			f64(resident_bytes()) / 1048576,
			f64(scenery.bytes) / 1048576,
		)
	}
}
