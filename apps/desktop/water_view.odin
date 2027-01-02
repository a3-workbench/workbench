// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/raster"

underwater_view: bool

// This is the minimum elevation accepted by the WRP loader. Using it for
// both the sweep and ray bounds keeps deep trenches reachable without
// rescanning a world after every terrain edit.
view_floor :: proc() -> f64 {
	return -12000 if underwater_view else 0
}

// Clip the eye-to-surface segment against the water plane. A camera
// looking through the surface only sees fog along the submerged part.
water_path :: proc(eye, end, length: f32) -> f32 {
	if eye >= 0 {
		if end >= 0 {return 0}
		return length * (-end) / (eye - end)
	}
	if end <= 0 {return length}
	return length * (-eye) / (end - eye)
}

// Leave some contrast for distant geometry in the editor. Terrain outside
// the detailed patch is drawn by SDL and receives a translucent overlay.
water_light :: proc(pixel: ^raster.Pixel, path: f32) {
	if path <= 0 {return}
	haze := path / (path + 42)
	if pixel.a == 0 {
		pixel^ = {28, 81, 96, u8(180 * haze)}
		return
	}
	weights := [3]f32{0.92, 0.70, 0.63}
	for tint, i in ([3]f32{28, 81, 96}) {
		weight := haze * weights[i]
		pixel[i] = u8(f32(pixel[i]) * (1 - weight) + tint * weight + 0.5)
	}
}

// A neutral sediment preview replaces the blue surface map on the seafloor.
// Sample world coordinates so the texture remains fixed as the eye moves.
seabed_color :: proc(pos: [2]f32, depth, distance: f32) -> raster.Pixel {
	detail := clamp(1 - distance / 65, 0, 1)
	grain := f32(0)
	if detail > 0 {
		p := [2]f32{max(pos.x, 0), max(pos.y, 0)} * 12
		h := u32(p.x) * 0x85ebca77 ~ u32(p.y) * 0x9e3779b1
		h = (h ~ (h >> 16)) * 0x7feb352d
		grain = (f32(h >> 24) / 255 - 0.5) * 18 * detail
	}
	light := 1 / (1 + 0.014 * depth)
	return {
		u8(45 + 110 * light + grain),
		u8(74 + 86 * light + grain),
		u8(76 + 48 * light + grain),
		255,
	}
}
