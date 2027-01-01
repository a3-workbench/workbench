// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/sqf"
import sdl "vendor:sdl3"

// A false condition bypasses the true body. The last true action joins
// the end block directly rather than falling through into Otherwise.
branch_wires :: proc(r: ^sdl.Renderer, s: ^Script_View, g: Script_Layout) {
	if s.flow.issue != "" {return}
	for block, i in s.blocks {
		if !sqf.starts_scope(block.kind) {continue}
		end := s.flow.partner[i]
		first := node_rect(s, g, i)
		last := node_rect(s, g, end)
		repeat := block.kind == .Repeat
		if repeat {
			side_wire(r, last, first, g, s.flow.depth[i], false, "Repeat")
			continue
		}
		target := last
		for j in i + 1 ..< end {
			if s.blocks[j].kind == .Else && s.flow.partner[j] == i {
				target = node_rect(s, g, j)
				side_wire(r, node_rect(s, g, j - 1), last, g, s.flow.depth[i], false, "Join")
				break
			}
		}
		side_wire(r, first, target, g, s.flow.depth[i], true, "False")
		ui_text(r, first.x + first.w - 70, first.y + first.h + 5, "True", Accent)
	}
}

side_wire :: proc(
	r: ^sdl.Renderer,
	a, b: Region,
	g: Script_Layout,
	depth: int,
	right: bool,
	label: string,
) {
	lane := max(a.x + a.w, b.x + b.w)
	edge := g.steps.x + g.steps.w - 18 - depth * 9
	x0, x1 := a.x + a.w, b.x + b.w
	y0, y1 := a.y + 52, b.y + 52
	if right {
		lane = max(lane + 12, edge)
	} else {
		lane = min(min(a.x, b.x) - 12, g.steps.x + 18 + depth * 9)
		x0, x1 = a.x, b.x
	}
	color := Gold if right else Accent
	dialog_color(r, color)
	sdl.RenderLine(r, f32(x0), f32(y0), f32(lane), f32(y0))
	sdl.RenderLine(r, f32(lane), f32(y0), f32(lane), f32(y1))
	sdl.RenderLine(r, f32(lane), f32(y1), f32(x1), f32(y1))
	x := x0 + 10 if right else x0 - ui_width(label) - 10
	ui_text(r, x, y0 - 21, label, color)
}
