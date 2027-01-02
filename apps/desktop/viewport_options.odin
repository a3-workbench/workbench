// SPDX-License-Identifier: MPL-2.0
package main

grass_enabled := true

leave_underwater :: proc() {
	if !underwater_view {return}
	underwater_view = false
	scenery.ready = false
	scenery.base.valid = false
	scenery.sun.reusable = false
}

viewport_option :: proc(v: ^Preview, cmd: Command) {
	if cmd == .Grass {
		grass_enabled = !grass_enabled
		scenery.ready = false
		v.status = "Nearby grass enabled." if grass_enabled else "Nearby grass hidden."
		return
	}
	if underwater_view {
		leave_underwater()
		v.status = "Water surface restored."
		return
	}
	if !has_elevation(v) {
		v.status = "Load a terrain to inspect the seabed."
		return
	}
	if desk.mode != .Split {view_command(v, .Relief)}
	underwater_view = true
	scenery.ready = false
	scenery.base.valid = false
	scenery.sun.reusable = false
	v.status = "Underwater view. Zoom toward the seabed to descend."
}
