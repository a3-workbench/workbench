// SPDX-License-Identifier: MPL-2.0
package scene

import "../mission"
import "../rap"

// Borrowed strings are valid until the source is released.
routes :: proc(source: string) -> ([dynamic]mission.Route_Node, bool) {
	if len(source) > 32 << 20 {return nil, false}
	if is_binary(source) {return rap.binary_routes(source)}
	return mission.text_routes(source)
}

// Re-read the committed group membership and fields before returning an owned copy.
with_waypoint :: proc(source: string, change: mission.Route_Change) -> (string, bool) {
	id := change.id
	if id < 0 {
		valid: bool
		id, valid = next_id(source)
		if !valid {return "", false}
	}
	out: string
	ok: bool
	if is_binary(
		source,
	) {out, ok = rap.with_waypoint(source, change)} else {out, ok = mission.with_waypoint(source, change)}
	if !ok {return "", false}
	nodes, parsed := routes(out)
	defer delete(nodes)
	if parsed {
		for n in nodes {
			if n.id == id &&
			   n.kind == "Waypoint" &&
			   n.parent >= 0 &&
			   nodes[n.parent].id == change.group &&
			   n.values == change.values {return out, true}
		}
	}
	delete(out)
	return "", false
}
