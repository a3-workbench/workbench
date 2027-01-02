// SPDX-License-Identifier: MPL-2.0
package mission

import "core:fmt"
import "core:strings"

unit_side :: proc(class: string) -> string {
	switch class {
	case "B_Soldier_F":
		return "West"
	case "O_Soldier_F":
		return "East"
	case "I_Soldier_F":
		return "Independent"
	}
	return ""
}

// Accept only SQM side literals. An empty hint keeps the built-in starter
// units working without an installed game or a loaded class index.
valid_unit_side :: proc(p: Entity) -> bool {
	if p.unit_side == "" {return true}
	if p.kind != "Object" {return false}
	switch p.unit_side {
	case "West", "East", "Independent", "Civilian":
		return true
	}
	return false
}

resolved_unit_side :: proc(p: Entity) -> string {
	return p.unit_side if p.unit_side != "" else unit_side(p.object_type)
}

group_count :: proc(props: []Entity) -> int {
	n := 0
	for p in props {if resolved_unit_side(p) != "" {n += 1}}
	return n
}

// Reserve group IDs after all positioned entities, including any later props.
write_group :: proc(
	b: ^strings.Builder,
	p: Entity,
	pos: [3]string,
	side: string,
	id: int,
	nl: string,
) {
	fmt.sbprintf(b, "            dataType=\"Group\";%s            side=\"%s\";%s", nl, side, nl)
	fmt.sbprintf(b, "            class Entities {{%s                items=1;%s", nl, nl)
	fmt.sbprintf(
		b,
		"                class Item0 {{%s                    dataType=\"Object\";%s",
		nl,
		nl,
	)
	fmt.sbprintf(
		b,
		"                    class PositionInfo {{ position[]={{%s,%s,%s}; };%s",
		pos[0],
		pos[1],
		pos[2],
		nl,
	)
	fmt.sbprintf(
		b,
		"                    side=\"%s\";%s                    flags=5;%s",
		side,
		nl,
		nl,
	)
	fmt.sbprintf(
		b,
		"                    class Attributes {{};%s                    id=%d;%s",
		nl,
		p.id,
		nl,
	)
	fmt.sbprintf(
		b,
		"                    type=\"%s\";%s                };%s            };%s",
		p.object_type,
		nl,
		nl,
		nl,
	)
	fmt.sbprintf(
		b,
		"            class Attributes {{};%s            id=%d;%s        };%s",
		nl,
		id,
		nl,
		nl,
	)
}
