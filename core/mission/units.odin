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

group_count :: proc(props: []Entity) -> int {
	n := 0
	for p in props {if unit_side(p.object_type) != "" {n += 1}}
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
