// SPDX-License-Identifier: MPL-2.0
package main

import "core:testing"

@(test)
named_layouts :: proc(t: ^testing.T) {
	defaults := profile_parse(nil)
	set := defaults
	d := Desk {
		left = 400,
		right = 250,
		grid = true,
		no_right = true,
		mode = .Split,
		prefs = {minimap = 1},
	}
	set[1] = snapshot_profile(&d, "Patrol overview")
	encoded := profile_bytes(set)
	testing.expect(t, profile_parse(encoded[:]) == set)
	testing.expect(t, profile_parse(encoded[:12]) == defaults)
	encoded[2] = 255
	encoded[28 * 2 + 1] = 222
	encoded[28 * 3 + 4] = 1
	testing.expect(t, profile_parse(encoded[:]) == set)
	encoded[28 + 3] = 255
	testing.expect(t, profile_parse(encoded[:]) == defaults)
}
