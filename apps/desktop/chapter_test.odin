// SPDX-License-Identifier: MPL-2.0
package main

import "../../core/mission"
import "../../core/scene"
import "core:testing"

// Exercise the save path without opening a display or changing shared UI state.
@(test)
chapter_save_preserves_original :: proc(t: ^testing.T) {
	source := mission.new_document()
	active, created, ok := scene.activate_section(source, 1)
	defer delete(active)
	testing.expect(t, ok && created)
	if !ok {return}
	initial, available := scene.read_intel(active)
	testing.expect(t, available)
	m := Mission_Map {
		chapter = 1,
		data    = transmute([]u8)active,
		env     = {initial, initial, initial, available},
	}
	m.env.current.hour = 17
	encoded, saved := encode_map(&m)
	defer delete(encoded)
	testing.expect(t, saved)
	if !saved {return}
	main, readable := scene.read_intel(encoded)
	testing.expect(t, readable && main.hour == 12)
	intro, added, opened := scene.activate_section(encoded, 1)
	defer delete(intro)
	intel, valid := scene.read_intel(intro)
	testing.expect(t, opened && !added && valid && intel.hour == 17)
}
