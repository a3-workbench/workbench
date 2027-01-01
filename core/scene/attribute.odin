// SPDX-License-Identifier: MPL-2.0
package scene

import "../mission"
import "../rap"

// The field list and its strings are owned by the caller. Release them using
// mission.destroy_attributes, even if the original source has been discarded.
attributes :: proc(source: string, id: int) -> ([]mission.Attribute, bool) {
	if is_binary(source) {return rap.attributes(source, id)}
	return mission.attributes(source, id)
}

set_attribute :: proc(source: string, id: int, path, value: string) -> (string, bool) {
	if is_binary(source) {return rap.set_attribute(source, id, path, value)}
	return mission.set_attribute(source, id, path, value)
}
