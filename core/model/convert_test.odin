// SPDX-License-Identifier: MPL-2.0
package model

import "core:testing"

@(test)
slot_overrides :: proc(t: ^testing.T) {
	opts, ok := parse(
		{
			"test.obj",
			"output.p3d",
			"--slot-material",
			"Metal=a/metal.rvmat",
			"--slot-texture",
			"Red Paint=a/red.paa",
			"--slot-texture",
			"Metal=a/metal.paa",
			"--material",
			"a/default.rvmat",
		},
	)
	testing.expect(t, ok && len(opts.slots) == 2)
	if !ok || len(opts.slots) != 2 {return}
	testing.expect(t, opts.slots[0] == Slot{"Metal", "a/metal.paa", "a/metal.rvmat"})
	testing.expect(t, opts.slots[1] == Slot{"Red Paint", "a/red.paa", ""})
	testing.expect(t, opts.material == "a/default.rvmat")
}

@(test)
invalid_mapping :: proc(t: ^testing.T) {
	for value in ([]string{"missing.paa", "=missing.paa", "Metal=", "Metal=../bad.paa", "Metal=a.rvmat", "Metal=drive:/bad.paa", "bad\nname=a.paa"}) {
		_, ok := parse({"test.fbx", "test.p3d", "--slot-texture", value})
		testing.expect(t, !ok)
	}
	_, duplicate := parse(
		{
			"test.fbx",
			"test.p3d",
			"--slot-material",
			"A=first.rvmat",
			"--slot-material",
			"A=second.rvmat",
		},
	)
	testing.expect(t, !duplicate)
}
