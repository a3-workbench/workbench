// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "core:fmt"
import "core:strings"
import sdl "vendor:sdl3"

entity_icon :: proc(p: mission.Entity) -> Icon {
	if player_slot(p) {return .Player}
	if character(p) {return .Character}
	switch p.kind {
	case "Marker":
		return .Flag
	case "Waypoint":
		return .Pin
	case "Trigger":
		return .Target
	}
	return .Box
}

point_color :: proc(kind: string) -> int {
	switch kind {
	case "Waypoint":
		return Gold
	case "Trigger":
		return 0xC4A7F2
	case "Marker":
		return 0x9CD4C0
	}
	return 0x95BAE6
}

matches :: proc(text, query: string) -> bool {
	if len(query) == 0 {return true}
	for i in 0 ..< (len(text) - len(query) + 1) {
		if strings.equal_fold(text[i:i + len(query)], query) {return true}
	}
	return false
}

outline :: proc(r: ^sdl.Renderer, m: ^Mission_Map, w: int) {
	if w == 0 {return}
	dialog_rect(r, 0, 76, w, desk.h - 104, Pane)
	icon(r, 14, 89, .Layers, Soft)
	ui_text(r, 39, 87, "Entities", Ink, true)
	n := fmt.tprintf("%d", len(m.points))
	ui_text(r, w - ui_width(n) - 17, 87, n, Soft)
	b := Region{11, 116, w - 23, 30}
	dialog_rect(r, b.x, b.y, b.w, b.h, Edge)
	if register(b, .Search) ||
	   desk.typing == .Search {dialog_rect(r, b.x, b.y, b.w, b.h, Accent, true)}
	icon(r, 20, 123, .Search, Soft)
	filter := desk.search
	if desk.typing == .Search {filter = fmt.tprintf("%s|", filter)}
	ui_text(
		r,
		45,
		122,
		filter if filter != "" else "Find entity",
		Ink if filter != "" else Soft,
		false,
		w - 86,
	)
	if desk.search != "" {button(r, {w - 45, 117, 32, 28}, .Cross, "", .Close)}
	visible := max(1, (desk.h - 190) / 28)
	desk.scroll = clamp(desk.scroll, 0, max(0, len(m.points) - visible))
	row := 0
	for p, i in m.points {
		if !matches(p.label, desk.search) &&
		   !matches(p.kind, desk.search) &&
		   !matches(entity_name(p), desk.search) &&
		   !matches(role_name(p), desk.search) &&
		   !matches(p.object_type, desk.search) &&
		   !matches(fmt.tprintf("%d", p.id), desk.search) {continue}
		row += 1
		if row <= desk.scroll {continue}
		y := 156 + (row - 1 - desk.scroll) * 28
		if y + 28 > desk.h - 28 {break}
		hover := register({0, y, w - 5, 28}, .Row, i)
		selected := i == m.selected
		if selected || hover {dialog_rect(r, 0, y, w - 5, 28, Chosen if selected else Raised)}
		if selected {dialog_rect(r, 0, y, 3, 28, Accent)}
		icon(r, 15, y + 6, entity_icon(p), point_color(p.kind))
		label := entity_name(p)
		ui_text(r, 42, y + 5, label, Ink, selected, w - 106)
		id := fmt.tprintf("%d", p.id)
		if p.id >= 0 {ui_text(r, w - 18 - ui_width(id), y + 5, id, Accent if selected else Soft)}
	}
	if row == 0 {ui_text(r, 15, 165, "No entities", Soft)}
	if row <= desk.scroll && desk.scroll > 0 {desk.scroll = max(0, row - visible)}
	if len(m.points) > visible && desk.search == "" {
		track := desk.h - 190
		size := max(20, track * visible / len(m.points))
		dialog_rect(
			r,
			w - 6,
			156 + desk.scroll * (track - size) / (len(m.points) - visible),
			3,
			size,
			Dim,
		)
	}
	dialog_rect(r, w - 1, 76, 1, desk.h - 104, Edge)
	if register(
		{w - 3, 76, 6, desk.h - 104},
		.Resize_Left,
	) {dialog_rect(r, w - 2, 76, 2, desk.h - 104, Accent)}
}

inspector :: proc(r: ^sdl.Renderer, v: ^Preview, a: Region) {
	x := a.x + a.w
	w := desk.w - x
	if w == 0 {return}
	m := &v.scene
	dialog_rect(r, x, 76, w, a.h, Pane)
	icon(r, x + 14, 89, .Settings, Soft)
	ui_text(r, x + 40, 87, "Inspector", Ink, true)
	dialog_rect(r, x, 114, w, 1, Edge)
	if m.selected >= 0 {
		p := m.points[m.selected]
		icon(r, x + 15, 132, entity_icon(p), point_color(p.kind))
		entity_details(r, p, x, w)
		dialog_rect(r, x, 194, w, 29, Raised)
		ui_text(r, x + 15, 199, "Position", Ink, true)
		for axis, i in ([3]int{0, 2, 1}) {
			y := 236 + 36 * i
			labels := [3]string{"East", "North", "Elevation"}; title := labels[i]
			ui_text(r, x + 15, y + 5, title, Soft)
			dialog_rect(r, x + 90, y, w - 103, 28, Edge)
			button(r, {x + 90, y, 32, 28}, .Minus, "", .Adjust, false, true, -(axis + 1))
			button(r, {desk.w - 45, y, 32, 28}, .Plus, "", .Adjust, false, true, axis + 1)
			value := fmt.tprintf("%.2f", p.position[axis])
			editing := desk.typing == .Coordinate && desk.axis == axis
			field := Region{x + 122, y, w - 167, 28}
			if register(field, .Coordinate, axis) ||
			   editing {dialog_rect(r, field.x, field.y, field.w, field.h, Accent, true)}
			if editing {value = fmt.tprintf("%s|", desk.query)}
			ui_text(
				r,
				field.x + max(3, (field.w - ui_width(value)) / 2),
				y + 5,
				value,
				Ink,
				false,
				field.w - 6,
			)
		}
		button(r, {x + 10, 352, 148, 31}, .Focus, "Focus selection", .Focus)
		button(r, {x + w - 89, 352, 78, 31}, .Copy, "Copy", .Copy_Position)
		selection_preview(r, v, x, w, p)
	} else {
		ui_text(r, x + 15, 132, "Mission", Ink, true)
		ui_text(r, x + 15, 165, "Format", Soft)
		format := "Binary SQM" if strings.has_prefix(string(m.data), "\x00raP") else "Text SQM"
		ui_text(r, x + 108, 165, format if m.data != nil else "No file", Ink)
		ui_text(r, x + 15, 193, "Positions", Soft)
		ui_text(r, x + 108, 193, fmt.tprintf("%d", len(m.points)), Ink)
		dialog_rect(r, x, 233, w, 29, Raised)
		ui_text(r, x + 15, 238, "Map key", Ink, true)
		for name, i in ([]string{"Object", "Marker", "Waypoint", "Trigger"}) {
			icon(
				r,
				x + 15,
				278 + 27 * i,
				entity_icon(mission.Entity{kind = name}),
				point_color(name),
			)
			ui_text(r, x + 43, 277 + 27 * i, name, Ink)
		}
	}
	if desk.prefs.minimap == 0 && desk.h > 665 {overview(r, v, map_area(a))}
	dialog_rect(r, x, 76, 1, a.h, Edge)
	if register({x - 3, 76, 6, a.h}, .Resize_Right) {dialog_rect(r, x, 76, 2, a.h, Accent)}
}

terrain_readout :: proc(r: ^sdl.Renderer, x, w: int, p: [3]f64) {
	if p.x < 0 || p.z < 0 || p.x >= 30720 || p.z >= 30720 {return}
	height := desk.heights[int(p.z / 7.5) * 4096 + int(p.x / 7.5)]
	dialog_rect(r, x, 403, w, 29, Raised)
	ui_text(r, x + 15, 409, "Altis", Ink, true)
	ui_text(r, x + 15, 450, "Terrain height", Soft)
	ui_text(r, x + 15, 478, "Above terrain", Soft)
	for value, i in ([2]f64{f64(height), p.y - f64(height)}) {
		text := fmt.tprintf("%.2f m", value)
		ui_text(r, x + w - 16 - ui_width(text), 450 + i * 28, text, Ink)
	}
}

selection_preview :: proc(r: ^sdl.Renderer, v: ^Preview, x, w: int, p: mission.Entity) {
	top := 401
	if desk.h >= 760 && len(desk.heights) > 0 && altis(v) {
		if _, valid := on_ground(p.position.x, p.position.z); valid {
			terrain_readout(r, x, w, p.position)
			top = 503
		}
	}
	bottom := desk.h - 46
	if desk.prefs.minimap == 0 && desk.h > 665 {bottom = mini_layout(v).box.y - 34}
	if p.kind == "Object" && bottom - top >= 60 {
		thumbnail(r, p.object_type, {x + 12, top, w - 24, min(160, bottom - top)})
	}
}
