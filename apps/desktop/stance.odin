// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "core:strings"
import sdl "vendor:sdl3"

STANCE_LABELS := [mission.Stance]string {
	.Auto   = "Auto",
	.Stand  = "Stand",
	.Crouch = "Crouch",
	.Prone  = "Prone",
}

stance_label :: proc(value: string) -> string {
	s, ok := mission.parse_stance(value)
	return STANCE_LABELS[s] if ok else value
}

stance_active :: proc(a: ^Attribute_Panel) -> bool {
	field := attribute_choice(a)
	return !a.searching && field != nil && field.path == "Attributes/unitPos"
}

stance_button :: proc(e: Region, s: mission.Stance) -> Region {
	w := e.w / len(STANCE_LABELS)
	return {e.x + int(s) * w + 2, e.y + (e.h - 32) / 2, w - 4, 32}
}

draw_stance :: proc(r: ^sdl.Renderer, a: ^Attribute_Panel, e: Region) {
	ui_text(r, e.x, e.y - 28, "Stance", Ink, true)
	current, ok := mission.parse_stance(string(a.editor.data[:]))
	for label, s in STANCE_LABELS {
		b := stance_button(e, s)
		selected := ok && current == s
		bg := Chosen if selected else Raised if inside(b) else Pane
		dialog_rect(r, b.x, b.y, b.w, b.h, bg)
		if selected && !a.searching {dialog_rect(r, b.x, b.y, b.w, b.h, Accent, true)}
		ui_text(
			r,
			b.x + max(2, (b.w - ui_width(label)) / 2),
			b.y + 7,
			label,
			Accent if selected else Ink,
			selected,
			b.w - 4,
		)
	}
}

choose_stance :: proc(a: ^Attribute_Panel, s: mission.Stance) {
	b := &a.editor
	b.mark, b.caret = 0, len(b.data)
	attribute_replace(b, mission.STANCE_VALUES[s], 16)
	a.message = ""
}

stance_click :: proc(a: ^Attribute_Panel, e: Region) {
	for _, s in STANCE_LABELS {if inside(stance_button(e, s)) {choose_stance(a, s); return}}
}

stance_key :: proc(a: ^Attribute_Panel, k: sdl.KeyboardEvent) -> bool {
	s, _ := mission.parse_stance(string(a.editor.data[:]))
	#partial switch k.scancode {
	case .RIGHT, .DOWN:
		choose_stance(a, mission.Stance((int(s) + 1) % 4))
	case .LEFT, .UP:
		choose_stance(a, mission.Stance((int(s) + 3) % 4))
	case .BACKSPACE, .DELETE:
		choose_stance(a, .Auto)
	case:
		return false
	}
	return true
}

has_stance :: proc(p: mission.Entity) -> bool {
	if character(p) || p.stance != .Auto || p.player != "" {return true}
	if p.kind != "Object" || scenery.worker != nil {return false}
	for item in scenery.data.archive.placeable {
		if item.side != "" && strings.equal_fold(item.class, p.object_type) {return true}
	}
	return false
}
