// SPDX-License-Identifier: MPL-2.0
package main

import "core:fmt"
import "core:math"
import "core:os"
import sdl "vendor:sdl3"

point_color :: proc(kind: string) -> int {
	switch kind {
	case "Waypoint":
		return 0xF1BA65
	case "Trigger":
		return 0xC2A1ED
	case "Marker":
		return 0x8DD9A0
	}
	return D_Accent
}

coordinate :: proc(v, spacing: f64) -> string {
	if spacing >= 1 {return fmt.tprintf("%.0f", v)}
	return fmt.tprintf("%.3f", v)
}

map_grid :: proc(r: ^sdl.Renderer, m: ^Mission_Map, w, h: int, scale: f64) -> f64 {
	spacing := f64(0.001)
	for spacing * scale < 70 {spacing *= 10}
	if spacing * scale > 360 {spacing /= 5} else if spacing * scale > 175 {spacing /= 2}
	step := scale * spacing
	left := m.center.x - f64(w / 2) / scale
	top := m.center.y + f64(h / 2) / scale
	east := math.ceil(left / spacing) * spacing
	north := math.floor(top / spacing) * spacing
	for x := (east - left) * scale; x < f64(w - 56); x += step {
		dialog_rect(r, int(x), 0, 1, h, 0x303941)
		dialog_text(r, int(x) + 4, 48, coordinate(east, spacing), D_Muted)
		east += spacing
	}
	for y := (top - north) * scale; y < f64(h); y += step {
		dialog_rect(r, 0, int(y), w, 1, 0x303941)
		if y > 82 &&
		   y < f64(h - 36) {dialog_text(r, 6, int(y) - 14, coordinate(north, spacing), D_Muted)}
		north -= spacing
	}
	return spacing
}

minimap :: proc(r: ^sdl.Renderer, m: ^Mission_Map, w, h: int, scale: f64) {
	if w < 640 || h < 360 {return}
	x, y := w - 162, h - 148
	dialog_rect(r, x, y, 148, 100, 0x101519)
	small := min(136 / max(50, m.span.x), 88 / max(50, m.span.y))
	for p in m.points {
		a, b := project(p, m.origin, small, 148, 100)
		dialog_rect(r, x + a - 1, y + b - 1, 3, 3, point_color(p.kind))
	}
	cx := 74 + (m.center.x - m.origin.x) * small
	cy := 50 - (m.center.y - m.origin.y) * small
	dx, dy := f64(w) * small / (2 * scale), f64(h - 72) * small / (2 * scale)
	l, t := int(clamp(cx - dx, 0, 147)), int(clamp(cy - dy, 0, 99))
	right, bottom := int(clamp(cx + dx, 0, 147)), int(clamp(cy + dy, 0, 99))
	if right > l && bottom > t {dialog_rect(r, x + l, y + t, right - l, bottom - t, D_Text, true)}
}

draw_map :: proc(view: Preview, r: ^sdl.Renderer, w, h: int) -> bool {
	m := view.scene
	scale := map_scale(&m, w, h)
	spacing := map_grid(r, &m, w, h, scale)
	for p, i in m.points {
		x, y := project(p, m.center, scale, w, h)
		if x < 0 || y < 0 || x > w || y > h {continue}
		dialog_rect(r, x - 4, y - 4, 9, 9, 0x101519)
		dialog_rect(r, x - 3, y - 3, 7, 7, point_color(p.kind))
		if i == m.selected {dialog_rect(r, x - 7, y - 7, 15, 15, D_Text, true)}
	}
	minimap(r, &m, w, h, scale)
	dialog_rect(r, 0, 0, w, 36, 0x24292F)
	dialog_text(r, 12, 14, os.base(os.dir(view.path)), D_Text, max(0, (w - 340) / 8))
	dialog_text(
		r,
		w - 306,
		14,
		fmt.tprintf(
			"%d positions    Grid %s m    N up",
			len(m.points),
			coordinate(spacing, spacing),
		),
		D_Muted,
	)
	dialog_rect(r, 0, h - 36, w, 36, 0x24292F)
	text := "Drag to pan    Scroll to zoom    Double-click to fit    Tab to cycle"
	if len(m.points) == 0 {text = "No positioned entities."}
	if m.selected >= 0 {
		p := m.points[m.selected]
		text = fmt.tprintf(
			"%s %d   E %.2f   N %.2f   Elev %.2f   %s",
			p.kind,
			p.id,
			p.position[0],
			p.position[2],
			p.position[1],
			p.object_type,
		)
	}
	if view.status != "" {text = view.status}
	dialog_text(r, 12, h - 22, text, D_Text, max(0, (w - 24) / 8))
	return sdl.RenderPresent(r)
}
