// SPDX-License-Identifier: MPL-2.0
package library

import "core:strings"

Placeable :: struct {
	class, title, side: string,
}

placeable_less :: proc(a, b: Placeable) -> bool {return a.class < b.class}

// Scope, simulation and side are inherited independently of the model.
// Only public CfgVehicles with SQM-safe identifiers can be placed.
@(private)
add_placeable :: proc(idx: ^Index, defs: Definitions, d: Definition) {
	for ch, i in d.class {
		if !(ch == '_' ||
			   ch >= 'A' && ch <= 'Z' ||
			   ch >= 'a' && ch <= 'z' ||
			   i > 0 && ch >= '0' && ch <= '9') {return}
	}
	scope, side := -1, -1
	soldier := false
	current := d
	for _ in 0 ..< 32 {
		if scope < 0 {scope = current.scope}
		if side < 0 {side = current.side}
		soldier =
			soldier || current.soldier || current.base == "camanbase" || current.base == "man"
		next, ok := defs[current.base]
		if !ok {break}
		current = next
	}
	if scope != 2 {return}
	faction := ""
	if soldier {
		if side < 0 || side > 3 {return}
		sides := [4]string{"East", "West", "Independent", "Civilian"}
		faction = sides[side]
	}
	append(&idx.placeable, Placeable{strings.clone(d.class), strings.clone(d.title), faction})
}
