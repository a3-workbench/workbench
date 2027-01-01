// SPDX-License-Identifier: MPL-2.0
package rap

import "core:strings"
import "core:testing"

@(test)
intel_rap_relocate :: proc(t: ^testing.T) {
	for original in ([]string{PROP_EMPTY, PROP_NESTED}) {
		set, ok := read_intel(original)
		testing.expect(t, ok)
		set.minute = 19
		set.fog = 0.25
		set.rain = 0.75
		set.wind = 0.5
		a, created := with_intel(original, set)
		defer delete(a)
		testing.expect(t, created)
		if !created {continue}
		set.minute = 57
		set.fog = 0.5
		b, changed := with_intel(a, set)
		defer delete(b)
		testing.expect(t, changed && len(a) == len(b))
		check, valid := read_intel(b)
		testing.expect(t, valid && check == set)
		if original ==
		   PROP_NESTED {testing.expect(t, strings.contains(b, "note\x00untouched\x00"))}
		pre, e1 := map_entities(original)
		post, e2 := map_entities(b)
		defer delete(pre)
		defer delete(post)
		testing.expect(t, e1 == .None && e2 == .None && len(pre) == len(post))
		for p, i in pre {testing.expect(t, i < len(post) && post[i] == p)}
	}
}
