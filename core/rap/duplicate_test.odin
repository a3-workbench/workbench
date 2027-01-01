// SPDX-License-Identifier: MPL-2.0
package rap

import "core:strings"
import "core:testing"

@(test)
duplicate_child_offsets :: proc(t: ^testing.T) {
	for kind in ([]string{"Object", "Trigger"}) {
		name := "Box" if kind == "Object" else "EmptyDetectorAreaR50"
		prop := Entity {
			id          = 20,
			kind        = kind,
			object_type = name,
			position    = {1, 2, 3},
		}
		source, err := append_props(PROP_NESTED, {prop})
		defer delete(source)
		testing.expect(t, err == .None)
		out, ok := duplicate(source, 20, 6, {5, 6, 7.25})
		defer delete(out)
		testing.expect(t, ok)
		if !ok {continue}
		points, status := map_entities(out)
		defer delete(points)
		testing.expect(t, status == .None && len(points) == 3)
		if len(points) != 3 {continue}
		testing.expect(t, points[1] == prop)
		prop.id = 6
		prop.position = {5, 6, 7.25}
		testing.expect(t, points[2] == prop)
		next, read := next_id(out)
		testing.expect(t, read == .None && next == 21)
		testing.expect(t, strings.contains(out, "note\x00untouched\x00"))
		for pair in ([][2]int{{5, 8}, {20, 7}, {20, 5}, {20, 6}, {-1, 12}}) {
			bad, valid := duplicate(out, pair[0], pair[1], {})
			defer delete(bad)
			testing.expect(t, !valid)
		}
	}
}
