// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strings"

Stance :: enum u8 {
	Auto,
	Stand,
	Crouch,
	Prone,
}
STANCE_VALUES := [Stance]string {
	.Auto   = "auto",
	.Stand  = "up",
	.Crouch = "middle",
	.Prone  = "down",
}

parse_stance :: proc(value: string) -> (Stance, bool) {
	for key, i in STANCE_VALUES {
		if strings.equal_fold(value, key) {return i, true}
	}
	return .Auto, false
}

// Both readers borrow string data from their source. Keep display preference
// independent of whether Eden serializes Attributes before or after the item.
Display :: struct {
	stance:                          Stance,
	name, text, description, player: string,
	is_player, playable, rectangle:  bool,
	a, b, angle:                     f64,
}

display_string :: proc(d: ^Display, name, value: string) {
	if value == "" {return}
	switch name {
	case "unitPos":
		d.stance, _ = parse_stance(value)
	case "name":
		d.name = value
	case "text":
		d.text = value
	case "description":
		d.description = value
	case "player":
		d.player = value
	case "markerType", "shape":
		d.rectangle = value == "RECTANGLE" || value == "Rectangle"
	}
}

display_number :: proc(d: ^Display, name: string, value: f64) {
	if !(abs(value) <= 1e8) {return}
	switch name {
	case "isPlayer":
		d.is_player = value == 1
	case "isPlayable":
		d.playable = value == 1
	case "sizeA", "a":
		d.a = max(0, value)
	case "sizeB", "b":
		d.b = max(0, value)
	case "angle":
		d.angle = value
	case "isRectangle", "rectangular":
		d.rectangle = value == 1
	}
}

apply_display :: proc(e: ^Entity, d: Display) {
	e.stance = d.stance
	e.label = d.name
	if e.label == "" {e.label = d.text}
	if e.label == "" {e.label = d.description}
	e.player = d.player
	if e.player == "" {
		if d.is_player {e.player = "PLAYER COMMANDER"} else if d.playable {e.player = "PLAY CDG"}
	}
	e.radius_a, e.radius_b, e.angle, e.rectangular = d.a, d.b, d.angle, d.rectangle
}
