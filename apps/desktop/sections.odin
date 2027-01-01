// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "core:fmt"
import sdl "vendor:sdl3"

sections_entities := [?]string {
	"Players",
	"Characters",
	"Objects",
	"Markers",
	"Triggers",
	"Waypoints",
	"Other",
}
folded: [len(sections_entities)]bool
reveal_selection: bool

section_of :: proc(p: mission.Entity) -> int {
	if player_slot(p) {return 0}
	if character(p) {return 1}
	switch p.kind {
	case "Object":
		return 2
	case "Marker":
		return 3
	case "Trigger":
		return 4
	case "Waypoint":
		return 5
	}
	return 6
}

section_rows :: proc(m: ^Mission_Map) -> ([]int, [len(sections_entities)]int) {
	counts: [len(sections_entities)]int
	buckets := make([]int, len(m.points), context.temp_allocator)
	for p, i in m.points {
		group := section_of(p)
		buckets[i] = -1
		if !matches(p.label, desk.search) &&
		   !matches(p.kind, desk.search) &&
		   !matches(sections_entities[group], desk.search) &&
		   !matches(entity_name(p), desk.search) &&
		   !matches(role_name(p), desk.search) &&
		   !matches(p.object_type, desk.search) &&
		   !matches(fmt.tprintf("%d", p.id), desk.search) {continue}
		if reveal_selection && i == m.selected {folded[group] = false}
		buckets[i] = group
		counts[group] += 1
	}
	rows := make([]int, len(m.points) + len(counts), context.temp_allocator)
	offset: [len(counts)]int
	at := 0
	for n, g in counts {
		if n == 0 {continue}
		rows[at] = -1 - g
		at += 1
		offset[g] = at
		if !folded[g] || desk.search != "" {at += n}
	}
	for g, i in buckets {
		if g < 0 || (folded[g] && desk.search == "") {continue}
		if reveal_selection && m.selected == i {desk.scroll = max(0, offset[g] - 4)}
		rows[offset[g]] = i
		offset[g] += 1
	}
	reveal_selection = false
	return rows[:at], counts
}

section_heading :: proc(r: ^sdl.Renderer, y, w, group, count: int) {
	b := Region{1, y, w - 6, 27}
	hover := register(b, .Fold, group)
	dialog_rect(r, b.x, b.y, b.w, b.h, Border if hover else Raised)
	closed := folded[group] && desk.search == ""
	icon(r, 10, y + 6, .Plus if closed else .Minus, Soft)
	ui_text(r, 33, y + 5, sections_entities[group], Ink, true, w - 85)
	label := fmt.tprintf("%d", count)
	ui_text(r, w - 18 - ui_width(label), y + 5, label, Soft)
}

entity_empty :: proc(r: ^sdl.Renderer, m: ^Mission_Map, w: int) {
	if desk.search != "" {ui_text(r, 15, 165, "No matches", Soft); return}
	if len(m.data) == 0 {
		ui_text(r, 15, 165, "No mission open", Soft)
		button(r, {10, 196, w - 20, 32}, .Plus, "New project", .New_Project)
		button(r, {10, 232, w - 20, 32}, .Folder, "Open file", .Open)
	} else {
		ui_text(r, 15, 165, "No entities yet", Soft)
		button(r, {10, 196, w - 20, 32}, .Box, "Place object", .Props)
	}
}
