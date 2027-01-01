// SPDX-License-Identifier: MPL-2.0
package scene

import "../mission"
import "../rap"

next_id :: proc(source: string) -> (int, bool) {
	if is_binary(source) {
		id, err := rap.next_id(source)
		return id, err == .None
	}
	id, err := mission.next_id(source)
	return id, err == .None
}

// Only a suffix of newly placed props may be appended. Existing points
// retain the source order used by the checked position writers.
append_objects :: proc(source: string, props: []mission.Entity) -> (string, Error) {
	if is_binary(source) {
		result, err := rap.append_props(source, props)
		if err != .None {return "", .Encode_Failed}
		return result, .None
	}
	result, err := mission.append_props(source, props)
	if err != .None {return "", .Encode_Failed}
	return result, .None
}
