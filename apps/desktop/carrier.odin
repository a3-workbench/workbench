// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/library"
import "../../core/odol"
import "core:fmt"
import "core:strings"

Carrier :: struct {
	enabled: bool,
	anchor:  int,
	slots:   [19]int,
	offsets: [19][3]f32,
}

// The Freedom anchor is a nonvisual object. Its named Memory selections
// position the deck and superstructure relative to the same Eden transform.
load_carrier :: proc(idx: ^library.Index) -> Carrier {
	anchor, found := library.model_slot(idx, "Land_Carrier_01_base_F")
	if !found {return {}}
	data, ok := library.read_model(idx, idx.paths[anchor])
	if !ok {return {}}
	defer delete(data)
	names: [19]string
	parts := [19]string {
		"hull_1",
		"hull_2",
		"hull_3_1",
		"hull_3_2",
		"hull_4_1",
		"hull_4_2",
		"hull_5_1",
		"hull_5_2",
		"hull_6_1",
		"hull_6_2",
		"hull_7_1",
		"hull_7_2",
		"hull_8_1",
		"hull_8_2",
		"hull_9_1",
		"hull_9_2",
		"island_1",
		"island_2",
		"island_3",
	}
	c := Carrier {
		anchor = anchor,
	}
	for part, i in parts {names[i] = fmt.tprintf("pos_%s", part)}
	if !odol.memory_points(data, names[:], c.offsets[:]) ||
	   len(idx.paths) + len(parts) > library.Path_Limit {return {}}
	for part, i in parts {
		at := strings.index_byte(part, '_') + 1
		c.slots[i] = len(idx.paths)
		append(
			&idx.paths,
			fmt.aprintf("a3/boat_f_jets/carrier_01/carrier_01_%s0%s_f.p3d", part[:at], part[at:]),
		)
	}
	c.enabled = true
	return c
}

record_placement :: proc(s: ^Scenery, item: Placed_Model, n: ^int) {
	if n^ >=
	   len(
		   s.placements,
	   ) {append(&s.placements, item); s.ready = false} else if s.placements[n^] != item {s.placements[n^] = item; s.ready = false}
	n^ += 1
}
