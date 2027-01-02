// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mesh"
import "../../core/mission"
import "core:math"

uniform_arm :: proc(v: mesh.Point) -> bool {
	x := abs(v.x)
	return(
		x >= 0.16 &&
		x <= 0.82 &&
		abs(v.z) <= 0.26 &&
		v.y >= -0.15 &&
		v.y <= 0.64 &&
		v.y >= 0.52 - x * 1.1 \
	)
}

// Arma's male uniform proxy uses an A-pose with the hands about 70 cm
// from the centre. Approximate a neutral stance once on the shared mesh,
// blending through the sleeve and elbow. No animation state is implied.
relax_uniform :: proc(m: ^mesh.Mesh, stance: mission.Stance = .Auto) {
	for &v in m.vertices {
		x := abs(v.x)
		if !uniform_arm(v) {
			if stance == .Prone {v.z += 0.17 * max(0, v.y)}
			continue
		}
		side := f32(-1) if v.x < 0 else f32(1)
		blend := clamp((x - 0.16) / 0.12, 0, 1)
		angle := f32(0.65) * blend * blend * (3 - 2 * blend)
		s, c := math.sin(angle), math.cos(angle)
		dx, dy := x - 0.196, v.y - 0.46
		v.x = side * (0.196 + dx * c + dy * s)
		v.y = 0.46 + dy * c - dx * s
		if stance == .Prone {
			// Upper arms point down to the ground. Return the forearms
			// forward from the elbows, alongside the face.
			upper := clamp((0.46 - v.y) / 0.315, 0, 1)
			lower := clamp((0.145 - v.y) / 0.42, 0, 1)
			v.z += 0.078 - 0.17 * upper + 0.045 * lower
			v.y += 0.092 * upper + 0.84 * lower
			v.x += side * (0.11 * upper - 0.20 * lower)
			continue
		}
		if stance == .Crouch {
			lower := clamp((0.16 - v.y) / 0.40, 0, 1)
			v.z -= 0.35 * lower + 0.36 * max(0, v.y) - 0.16
			v.y += 0.23 * lower - 0.45
			continue
		}
		// Let the forearm fall slightly forward instead of through the thigh.
		bend := clamp((0.22 - v.y) / 0.15, 0, 1) * 0.24
		y, z := v.y - 0.15, v.z + 0.08
		v.y = 0.15 + y * math.cos(bend) - z * math.sin(bend)
		v.z = -0.08 + z * math.cos(bend) + y * math.sin(bend)
	}
}
