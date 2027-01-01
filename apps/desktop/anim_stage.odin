// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import sdl "vendor:sdl3"

// Side elevation for timing and stance only. These poses never sample RTMs.
Anim_Pose :: [10][2]f32
anim_pose :: proc(a: ^Anim_Editor, index: int) -> Anim_Pose {
	for i := index; i >= 0; i -= 1 {
		#partial switch a.cues[i].kind {
		case .Wait:
			continue
		case .Kneel:
			return {
				{1, 118},
				{0, 103},
				{-5, 52},
				{23, 82},
				{41, 95},
				{-9, 12},
				{-48, 5},
				{36, 54},
				{40, 5},
				{51, 93},
			}
		case .Prone:
			return {
				{61, 32},
				{44, 25},
				{-12, 17},
				{62, 6},
				{89, 18},
				{-52, 17},
				{-93, 6},
				{-46, 6},
				{-82, 3},
				{97, 18},
			}
		case .Sit:
			return {
				{0, 76},
				{1, 63},
				{-8, 9},
				{14, 34},
				{28, 32},
				{30, 15},
				{64, 4},
				{24, 33},
				{49, 6},
				{40, 30},
			}
		case:
			break
		}
		break
	}
	return {
		{4, 162},
		{0, 145},
		{-6, 87},
		{15, 116},
		{38, 137},
		{-14, 45},
		{-25, 5},
		{12, 48},
		{22, 5},
		{53, 137},
	}
}

anim_stage :: proc(r: ^sdl.Renderer, a: ^Anim_Editor, b: Region) {
	dialog_rect(r, b.x, b.y, b.w, b.h, Edge)
	i, t := anim_at(a, a.elapsed)
	ui_text(r, b.x + 12, b.y + 9, "Stance guide", Soft, true, b.w - 22)
	if i < 0 {return}
	pose := anim_pose(a, i)
	if i > 0 && !a.cues[i].instant {
		before := anim_pose(a, i - 1)
		p := clamp(f32(t) / f32(min(a.cues[i].duration, 420)), 0, 1)
		for &joint, k in pose {joint = before[k] + (joint - before[k]) * p * p * (3 - 2 * p)}
	}
	scale := min(f32(b.h - 85) / 180, f32(b.w - 20) / 206)
	floor := b.y + b.h - 42
	for &joint in pose {joint = {f32(b.x + b.w / 2) + scale * joint.x, f32(floor) - scale * joint.y}}
	for y := floor; y > b.y + 35; y -= 32 {dialog_rect(r, b.x + 10, y, b.w - 20, 1, Pane)}
	dialog_rect(r, b.x + 10, floor, b.w - 20, 1, Border)
	for pair, j in ([9][2]int{{2, 5}, {5, 6}, {1, 2}, {2, 7}, {7, 8}, {0, 1}, {1, 3}, {3, 4}, {4, 9}}) {
		color := Dim if j < 2 else Accent
		dialog_color(r, color)
		start, end := pose[pair.x], pose[pair.y]
		for d in -2 ..= 2 {
			sdl.RenderLine(r, start.x + f32(d), start.y, end.x + f32(d), end.y)
			sdl.RenderLine(r, start.x, start.y + f32(d), end.x, end.y + f32(d))
		}
	}
	for point, j in pose {
		radius := max(5, int(10 * scale)) if j == 0 else 3
		for dy in -radius ..= radius {
			x := 0
			for x * x + dy * dy < radius * radius {x += 1}
			dialog_rect(r, int(point.x) - x, int(point.y) + dy, 2 * x + 1, 1, Ink)
		}
	}
	ui_text(
		r,
		b.x + 12,
		floor + 11,
		fmt.tprintf("%02d   %s", i + 1, anim_labels[a.cues[i].kind]),
		Accent,
		false,
		b.w - 24,
	)
}
