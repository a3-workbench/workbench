// SPDX-License-Identifier: MPL-2.0
package rap

import "../mission"
import "core:strings"
import "core:testing"

@(test)
add_waypoint_in_group :: proc(t: ^testing.T) {
	change := mission.Route_Change {
		group    = 7,
		id       = -1,
		position = {1, 2, 3},
		values   = {"Move", "NORMAL", "SAFE", "FILE"},
	}
	out, ok := with_waypoint(PROP_NESTED, change)
	defer delete(out)
	testing.expect(t, ok && strings.contains(out, "note\x00untouched"))
	nodes, valid := binary_routes(out)
	defer delete(nodes)
	testing.expect(
		t,
		valid &&
		len(nodes) == 3 &&
		nodes[2].parent == 0 &&
		nodes[2].id == 8 &&
		nodes[2].values == change.values,
	)
	change.id = 5
	change.values[0] = "SeekAndDestroy"
	second, edited := with_waypoint(out, change)
	defer delete(second)
	testing.expect(t, edited)
	items, parsed := binary_routes(second)
	defer delete(items)
	testing.expect(t, parsed && len(items) == 3 && items[1].values == change.values)
	change.values[0] = "Move"
	third, changed := with_waypoint(second, change)
	defer delete(third)
	result, found := binary_routes(third)
	defer delete(result)
	testing.expect(t, changed && found && len(result) == 3 && result[1].values == change.values)
}
