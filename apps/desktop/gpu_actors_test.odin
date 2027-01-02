// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "core:fmt"
import "core:testing"
import sdl "vendor:sdl3"

// Verify a real streamed mesh hit for each placement, independently of
// the editor's 2D symbol layer. Also exercise the transition to distant LODs.
gpu_check_actors :: proc(t: ^testing.T, v: ^Preview, r: ^sdl.Renderer, a: Region) {
	defer delete(v.scene.points)
	defer desk.camera = {}
	desk.camera = {
		center   = {14600, 16730},
		distance = 19,
		pitch    = 0.35,
		yaw      = 0.1,
	}
	for class, i in ([3]string{"B_Soldier_SL_F", "B_MRAP_01_F", "Land_Cargo20_blue_F"}) {
		x := 14595.0 + 5 * f64(i)
		h, _ := on_ground(x, 16730)
		append(
			&v.scene.points,
			mission.Entity {
				kind = "Object",
				object_type = class,
				position = {x, h, 16730},
				angles = {0, 2.4, 0},
			},
		)
	}
	for distance in ([2]f64{19, 110}) {
		desk.camera.distance = distance
		perspective(v, r, a)
		if !sdl.RenderPresent(r) || !gpu_settle(v, r, a) {testing.expect(t, false); return}
		testing.expect(t, len(scenery.placements) == 3)
		for p, i in v.scene.points {
			point := p.position
			point.y += 0.9
			x, y, ok := entity_pixel(a, point, true)
			hit := false
			if ok {
				for dy in -6 ..= 6 {
					for dx in -3 ..= 3 {
						id, _ := gpu_pick(&scenery, &scenery.gpu.camera, x + dx, y + dy)
						if id == Mission_Bit | u32(i) {hit = true; break}
					}
					if hit {break}
				}
			}
			fmt.println("Placement", distance, p.object_type, hit)
			testing.expect(t, hit)
		}
		if distance == 19 {gpu_capture(t, v, r, a, "actors.png")}
	}
}
