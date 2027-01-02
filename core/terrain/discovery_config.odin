// SPDX-License-Identifier: MPL-2.0
package terrain

import "../rap"
import "core:strings"

// Read only CfgWorlds.<class>.worldName. No scripts, includes or external
// paths are evaluated. Forward class references are skipped.
@(private)
config_world :: proc(data, world: string) -> string {
	if len(data) < 16 || data[:4] != "\x00raP" {return ""}
	r := rap.Reader {
		data   = data,
		at     = 16,
		budget = 100000,
	}
	for target, depth in ([3]string{"CfgWorlds", world, "worldName"}) {
		rap.text(&r)
		count := rap.count(&r)
		found := false
		for _ in 0 ..< count {
			switch rap.octet(&r) {
			case 0:
				key := rap.text(&r)
				off := rap.word(&r)
				if off < r.at || off >= len(data) {return ""}
				if depth < 2 && strings.equal_fold(key, target) {
					r.at = off
					found = true
				}
			case 1:
				kind := rap.octet(&r)
				key := rap.text(&r)
				if depth == 2 && kind == 0 && strings.equal_fold(key, target) {return rap.text(&r)}
				rap.skip_value(&r, kind, 0)
			case 2:
				rap.text(&r)
				rap.skip_value(&r, 3, 0)
			case 3, 4:
				rap.text(&r)
			case 5:
				rap.word(&r)
				rap.text(&r)
				rap.skip_value(&r, 3, 0)
			case:
				return ""
			}
			if r.err != .None {return ""}
			if found {break}
		}
		if !found {return ""}
	}
	return ""
}
