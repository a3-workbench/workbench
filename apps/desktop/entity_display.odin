// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "core:fmt"
import "core:math"
import "core:strings"
import sdl "vendor:sdl3"

display_names: map[string]string

player_slot :: proc(p: mission.Entity) -> bool {
	return(
		p.player != "" &&
		!strings.equal_fold(p.player, "NONE") &&
		!strings.equal_fold(p.player, "NON PLAYABLE") \
	)
}

character :: proc(p: mission.Entity) -> bool {
	if p.kind != "Object" {return false}
	for prefix in ([]string{"C_man_", "B_Soldier", "O_Soldier", "I_Soldier", "B_G_Soldier", "O_G_Soldier", "I_G_Soldier", "B_T_Soldier", "O_T_Soldier", "B_recon", "O_recon", "B_medic", "I_medic", "O_medic", "B_crew", "I_crew", "O_crew", "B_Pilot", "O_Pilot", "I_Pilot"}) {
		if len(p.object_type) >= len(prefix) &&
		   strings.equal_fold(p.object_type[:len(prefix)], prefix) {return true}
	}
	return false
}

entity_name :: proc(p: mission.Entity) -> string {
	if p.kind != "Object" && p.label != "" {return friendly_label(p.label)}
	if p.kind == "Trigger" {return "Trigger"}
	if p.object_type == "" {return friendly_label(p.label) if p.label != "" else p.kind}
	key := strings.to_lower(p.object_type, context.temp_allocator)
	if title := display_names[key]; title != "" {return title}
	if p.label != "" {return friendly_label(p.label)}
	for prop in catalogue {if strings.equal_fold(prop.class, p.object_type) {return prop.name}}
	if key == "ellipse" {return "Ellipse"}
	if key == "rectangle" {return "Rectangle"}
	if key == "select" {return "Selection"}
	title := p.object_type
	if strings.has_prefix(key, "land_") {title = title[5:]}
	if strings.has_suffix(title, "_F") {title = title[:len(title) - 2]}
	readable, _ := strings.replace_all(title, "_", " ", context.temp_allocator)
	return readable
}

role_name :: proc(p: mission.Entity) -> string {
	if player_slot(p) {return "Player" if strings.has_prefix(p.player, "PLAYER") else "Playable"}
	if character(p) {return "Character"}
	return p.kind
}

draw_symbol :: proc(r: ^sdl.Renderer, p: mission.Entity, x, y: int, selected: bool) {
	color := Gold if selected else point_color(p.kind)
	if player_slot(p) || character(p) || p.kind == "Trigger" {
		dialog_rect(r, x - 10, y - 10, 21, 21, Edge)
		icon(r, x - 8, y - 8, entity_icon(p), color)
		return
	}
	sizes := [3]int{4, 6, 2}
	size := sizes[desk.prefs.marker]
	dialog_rect(r, x - size - 2, y - size - 2, 2 * size + 5, 2 * size + 5, Edge)
	dialog_rect(r, x - size, y - size, 2 * size + 1, 2 * size + 1, color)
}

area_radii :: proc(p: mission.Entity) -> (f64, f64) {
	a, b := p.radius_a, p.radius_b
	if p.kind == "Trigger" && p.object_type == "EmptyDetectorAreaR50" {
		if a == 0 {a = 50}
		if b == 0 {b = 50}
	}
	return a, b
}

draw_extent :: proc(r: ^sdl.Renderer, p: mission.Entity, x, y: int, scale: f64, selected: bool) {
	if p.kind != "Trigger" && p.kind != "Marker" {return}
	a, b := area_radii(p)
	if a <= 0 || b <= 0 || max(a, b) * scale < 3 {return}
	angle := p.angle * math.PI / 180
	s, c := math.sin(angle), math.cos(angle)
	rect := p.rectangular || strings.equal_fold(p.object_type, "rectangle")
	corners := [4][2]f64{{-1, -1}, {1, -1}, {1, 1}, {-1, 1}}
	n := 4 if rect else 64
	dialog_color(r, Gold if selected else point_color(p.kind))
	last: sdl.FPoint
	for i in 0 ..= n {
		v := corners[i % 4]
		if !rect {
			t := f64(i) * 2 * math.PI / f64(n)
			v = {math.cos(t), math.sin(t)}
		}
		dx, dy := v.x * a * scale, v.y * b * scale
		point := sdl.FPoint{f32(f64(x) + dx * c - dy * s), f32(f64(y) + dx * s + dy * c)}
		if i > 0 {sdl.RenderLine(r, last.x, last.y, point.x, point.y)}
		last = point
	}
}

entity_details :: proc(r: ^sdl.Renderer, p: mission.Entity, x, w: int) {
	label := fmt.tprintf("%s %d", role_name(p), p.id)
	if p.kind == "Trigger" {
		a, b := area_radii(p)
		if a > 0 && b > 0 {label = fmt.tprintf("Trigger %d    %.0f × %.0f m", p.id, a * 2, b * 2)}
	}
	ui_text(r, x + 42, 131, label, Ink, true, w - 50)
	if p.object_type != "" {ui_text(r, x + 15, 161, p.object_type, Soft, false, w - 30)}
}

friendly_label :: proc(label: string) -> string {
	if len(label) > 256 {return label[:256]}
	text, _ := strings.replace_all(label, "_", " ", context.temp_allocator)
	if len(text) > 0 && text[0] >= 'a' && text[0] <= 'z' {
		return fmt.tprintf("%c%s", rune(text[0] - 32), text[1:])
	}
	return text
}
