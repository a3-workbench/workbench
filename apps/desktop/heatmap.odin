// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:math"
import sdl "vendor:sdl3"

Heat_Options :: struct {
	enabled, bins: bool,
	texture:       ^sdl.Texture,
	filter, size:  int,
}
Heat_Result :: struct {
	peak_center:                      [2]f64,
	metres, total, under_mouse, peak: int,
}
Heat_Key :: struct {
	east, north: int,
}
heat_sizes := [?]int{0, 10, 25, 50, 100, 250, 500}
heat_colors := [?]int{0x4386EB, 0x42CFC7, 0xFFE169, 0xFF943F, 0xEA4763}

heat_command :: proc(m: ^Mission_Map, slot: int) {
	h := &desk.heat
	switch slot {
	case 0:
		h.enabled = !h.enabled || desk.mode == .Relief
		if desk.mode == .Relief {leave_underwater(); desk.mode = .Map_View}
	case 1:
		h.filter = (h.filter + 1) % (len(sections_entities) + 1)
	case 2:
		h.size = (h.size + 1) % len(heat_sizes)
	case 3:
		h.enabled = false
	case 6, 7:
		h.bins = slot == 7
	case 5:
		a := map_area(layout())
		width := heat_width(map_scale(m, a.w, a.h), h.size)
		cells := make(map[Heat_Key]int, context.temp_allocator)
		summary := heat_counts(m, h.filter, width, &cells)
		if summary.total > 0 {m.center = summary.peak_center}
	}
}

heat_width :: proc(scale: f64, size: int) -> int {
	if size != 0 {return heat_sizes[size]}
	width := 1
	for f64(width) * scale < 42 && width < 100_000_000 {
		if f64(width * 2) * scale >= 42 {return width * 2}
		if f64(width * 5) * scale >= 42 {return width * 5}
		width *= 10
	}
	return width
}

heat_band :: proc(n: int) -> int {
	if n >= 16 {return 4}
	if n >= 8 {return 3}
	if n >= 4 {return 2}
	if n >= 2 {return 1}
	return 0
}

// Anchor bins to the world's origin so panning cannot regroup a cluster.
// Count all entities, even on the hidden side of a partially visible cell.
heat_counts :: proc(
	m: ^Mission_Map,
	filter, metres: int,
	cells: ^map[Heat_Key]int,
) -> Heat_Result {
	result := Heat_Result {
		metres = metres,
	}
	for p in m.points {
		if filter != 0 && section_of(p) != filter - 1 {continue}
		key := Heat_Key {
			int(math.floor(p.position.x / f64(metres))),
			int(math.floor(p.position.z / f64(metres))),
		}
		n := cells[key] + 1
		cells[key] = n
		result.total += 1
		if n > result.peak {
			result.peak = n
			result.peak_center = ([2]f64{f64(key.east), f64(key.north)} + 0.5) * f64(metres)
		}
	}
	return result
}

heat_region :: proc(k: Heat_Key, a: Region, center: [2]f64, scale: f64, width: int) -> Region {
	x := f64(a.x + a.w / 2) + (f64(k.east * width) - center.x) * scale
	y := f64(a.y + a.h / 2) + (center.y - f64((k.north + 1) * width)) * scale
	side := f64(width) * scale
	left := max(a.x, int(math.round(x)))
	top := max(a.y, int(math.round(y)))
	right := min(a.x + a.w, int(math.round(x + side)))
	bottom := min(a.y + a.h, int(math.round(y + side)))
	return {left, top, right - left, bottom - top}
}

draw_heat_cells :: proc(r: ^sdl.Renderer, m: ^Mission_Map, a: Region, scale: f64) -> Heat_Result {
	if !desk.heat.enabled {return {}}
	width := heat_width(scale, desk.heat.size)
	cells := make(map[Heat_Key]int, context.temp_allocator)
	summary := heat_counts(m, desk.heat.filter, width, &cells)
	if !desk.heat.bins && summary.total > 0 && smooth_heat(r, cells, a, m.center, scale, width) {
		if inside(a) {
			east := m.center.x + f64(desk.x - a.x - a.w / 2) / scale
			north := m.center.y - f64(desk.y - a.y - a.h / 2) / scale
			summary.under_mouse =
				cells[Heat_Key{int(math.floor(east / f64(width))), int(math.floor(north / f64(width)))}]
		}
		return summary
	}
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_BLEND)
	for k, n in cells {
		b := heat_region(k, a, m.center, scale, width)
		if b.w <= 0 || b.h <= 0 {continue}
		if inside(b) {summary.under_mouse = n}
		band := heat_band(n)
		c := heat_colors[band]
		sdl.SetRenderDrawColor(r, u8(c >> 16), u8(c >> 8), u8(c), u8(115 + 20 * band))
		rect := sdl.FRect{f32(b.x), f32(b.y), f32(b.w), f32(b.h)}
		sdl.RenderFillRect(r, &rect)
	}
	sdl.SetRenderDrawBlendMode(r, sdl.BLENDMODE_NONE)
	return summary
}

heat_legend :: proc(r: ^sdl.Renderer, a: Region, h: Heat_Result) {
	x, y, w := a.x + 10, a.y + 10, min(294, a.w - 20)
	if w < 32 || a.h < 140 {return}
	compact := w < 290
	if w < 154 || a.h < 188 {
		button(r, {x, y, 32, 32}, .Cross, "", .Heatmap, true, true, 3)
		return
	}
	height := 160 if compact else 128
	dialog_rect(r, x, y, w, height, Pane)
	if register({x, y, w, height}, .Heatmap, 4) {hovered = 0}
	button(r, {x + w - 32, y, 32, 32}, .Cross, "", .Heatmap, false, true, 3)
	label := "All entities" if desk.heat.filter == 0 else sections_entities[desk.heat.filter - 1]
	size := fmt.tprintf("%d m", h.metres)
	if desk.heat.size == 0 {size = fmt.tprintf("Auto %s", size)}
	bx, by, bw := x + 132, y, w - 164
	if compact {bx, by, bw = x, y + 32, w}
	button(r, {x, y, min(132, w - 32), 32}, .Layers, "", .Heatmap, false, true, 1)
	ui_text(r, x + 31, y + 7, label, Ink, false, min(96, w - 66))
	button(r, {bx, by, bw, 32}, .Ruler, "", .Heatmap, false, true, 2)
	ui_text(r, bx + 31, by + 7, size, Ink, false, bw - 36)
	y = by + 32
	for title, i in ([2]string{"Smooth", "Cells"}) {
		left := x + i * w / 2
		selected := (i == 1) == desk.heat.bins
		hover := register({left, y, w / 2, 30}, .Heatmap, 6 + i)
		dialog_rect(r, left, y, w / 2, 30, Chosen if selected else Raised if hover else Pane)
		ui_text(r, left + (w / 2 - ui_width(title)) / 2, y + 6, title, Accent if selected else Ink)
	}
	y += 34
	tiers := [5]string{"1", "2–3", "4–7", "8–15", "16+"}
	if w < 201 {tiers = {"1", "2", "4", "8", "16+"}}
	for tier, i in tiers {
		left := x + 8 + i * (w - 16) / 5
		dialog_rect(r, left, y, (w - 16) / 5 - 1, 5, heat_colors[i])
		ui_text(r, left, y + 6, tier, Soft)
	}
	if h.total ==
	   0 {ui_text(r, x + 8, y + 32, "No matching entities", Soft, false, w - 16); return}
	peak := fmt.tprintf("Peak %d", h.peak)
	button(r, {x, y + 26, min(116, w / 2 + 12), 32}, .Focus, "", .Heatmap, false, true, 5)
	ui_text(r, x + 31, y + 33, peak, Ink, false, min(80, w / 2 - 22))
	info := fmt.tprintf("%d total    Here %d", h.total, h.under_mouse)
	if compact {info = fmt.tprintf("Here %d", h.under_mouse)}
	offset := min(120, w / 2 + 16)
	ui_text(r, x + offset, y + 33, info, Soft, false, w - offset - 4)
}
