// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mesh"
import "../../core/mission"
import "core:math"

// One independent pair of LODs per posed uniform. A standing instance
// can share the scene without sharing the altered vertices. Reserve slots
// only, the normal stream and geometry budget own all resident data.
Pose_Capacity :: 512

pose_base :: proc(s: ^Scenery, slot, start: int) -> (int, bool) {
	if cached, ok := s.pose_slots[slot]; ok {return cached, true}
	n := len(s.pose_slots) * 2
	if n >= Pose_Capacity || start + n + 1 >= len(s.cache) {return 0, false}
	s.pose_slots[slot] = start + n
	return start + n, true
}

// Approximate a bent knee using the ankle, knee and hip of the standard
// uniform. Blend the offsets through each joint before the first upload.
crouch_uniform :: proc(shape: ^Shape, m: ^mesh.Mesh) {
	shape.crouched = true
	for &v in m.vertices {
		h := v.y - shape.foot
		if uniform_arm(v) {continue}
		shin := clamp((h - 0.1) / 0.39, 0, 1)
		thigh := clamp((h - 0.49) / 0.42, 0, 1)
		// Rotate the depth through the leg so the bent thigh retains its volume.
		knee := clamp((h - 0.44) / 0.1, 0, 1)
		hip := clamp((h - 0.81) / 0.16, 0, 1)
		blend := knee - hip
		v.y += (0.63 * shin * (1 - knee) - 0.95 * blend) * v.z
		v.z *= 1 - 0.8 * blend
		v.y -= 0.09 * shin + 0.36 * thigh
		v.z -= 0.25 * shin - 0.41 * thigh + 0.36 * max(0, h - 0.91)
	}
}

body_pose :: proc(p: Placement, shape: ^Shape, stance: mission.Stance) -> Placement {
	// The uniform and face nose point along model -Z. The saved heading
	// points along the positive forward basis of the placement.
	out := p
	out[0], out[2] = -p[0], -p[2]
	if stance == .Prone {
		out[1], out[2] = p[2], p[1]
		out[3] += p[1] * 0.155
	} else {out[3] -= p[1] * shape.foot}
	return out
}

head_pose :: proc(p: Placement, shape: ^Shape, stance: mission.Stance) -> Placement {
	out := p
	if shape.crouched {
		out[3] -= p[1] * 0.45
		out[3] -= p[2] * (-0.16 + 0.36 * (0.65 - shape.foot - 0.91))
	} else if stance == .Prone {
		// Keep the pivot on the neck, lifting the face away from the terrain.
		s, c := math.sin(f32(1.28)), math.cos(f32(1.28))
		out[1], out[2] = p[1] * c + p[2] * s, p[2] * c - p[1] * s
		out[3] += (p[1] - out[1]) * 0.56 + p[2] * 0.095
	}
	return out
}
