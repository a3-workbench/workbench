// SPDX-License-Identifier: MPL-2.0
package mission

import "core:strings"
import "core:testing"

@(test)
regroup_soldiers :: proc(t: ^testing.T) {
	source, err := append_props(
		new_document(),
		[]Entity {
			{id = 1, kind = "Object", object_type = "B_Soldier_F", position = {100, 6, 30}},
			{id = 2, kind = "Object", object_type = "B_Soldier_F", position = {110, 5, 34}},
			{id = 3, kind = "Object", object_type = "O_Soldier_F", position = {120, 2, 40}},
		},
	)
	defer delete(source)
	testing.expect_value(t, err, .None)
	changes: map[int]int
	changes[2] = 2
	defer delete(changes)
	grouped, ok := with_groups(source, changes)
	defer delete(grouped)
	testing.expect(t, ok)
	if !ok {return}
	nodes, valid := text_routes(grouped)
	defer delete(nodes)
	testing.expect(t, valid && len(nodes) == 5)
	if len(nodes) != 5 {return}
	testing.expect(
		t,
		nodes[1].parent == 0 &&
		nodes[2].parent == 0 &&
		nodes[1].flags.text == "7" &&
		nodes[2].flags.text == "5",
	)
	testing.expect(t, strings.contains(grouped, "110,5,34"))
	changes[2] = -1
	split, ready := with_groups(grouped, changes)
	defer delete(split)
	testing.expect(t, ready)
	items, parsed := text_routes(split)
	defer delete(items)
	testing.expect(
		t,
		parsed && len(items) == 6 && items[5].id == 2 && items[5].parent == 4 && items[4].id == 7,
	)
	changes[2] = 4
	bad, accepted := with_groups(source, changes)
	defer delete(bad)
	testing.expect(t, !accepted)
}
