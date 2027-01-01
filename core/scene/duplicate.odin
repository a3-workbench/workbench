// SPDX-License-Identifier: MPL-2.0
package scene

import "../mission"
import "../rap"

// An owned copy, including the source item's raw attributes. Unlike adding
// catalogue props, the new entity remains in the original group or layer.
duplicate :: proc(source: string, source_id, new_id: int, position: [3]f64) -> (string, bool) {
	if is_binary(source) {return rap.duplicate(source, source_id, new_id, position)}
	return mission.duplicate(source, source_id, new_id, position)
}
