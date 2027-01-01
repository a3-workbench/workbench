// SPDX-License-Identifier: MPL-2.0
package main

import "core:strings"
import "core:testing"

@(test)
anim_sequence :: proc(t: ^testing.T) {
	a: Anim_Editor
	defer anim_destroy(&a)
	script_input(&a.target.editor, "guard_2")
	anim_add(&a, .Stand)
	anim_add(&a, .Kneel)
	anim_add(&a, .Wait)
	code, ok := anim_sqf(&a)
	defer delete(code)
	testing.expect(
		t,
		ok && strings.contains(code, "missionNamespace getVariable [\"guard_2\", objNull]"),
	)
	testing.expect(
		t,
		strings.contains(code, "switchMove \"AmovPercMstpSrasWrflDnon\";\nsleep 2.000;"),
	)
	testing.expect(
		t,
		strings.contains(
			code,
			"playMove \"AmovPknlMstpSrasWrflDnon\";\nsleep 2.000;\nsleep 2.000;",
		),
	)
	script_input(&a.target.editor, "bad\";exit")
	_, valid := anim_sqf(&a)
	testing.expect(t, !valid)
	anim_select(&a, 0)
	a.playing = true
	a.last = 100
	anim_tick(&a, 2300)
	i, progress := anim_at(&a, a.elapsed)
	testing.expect(t, i == 1 && progress == 200)
	anim_tick(&a, 6200)
	testing.expect(t, !a.playing && a.elapsed == 6000)
	anim_scrub(&a, {0, 0, 600, 50}, 300)
	testing.expect(t, a.selected == 1 && a.elapsed == 3000)
	anim_order(&a, -1)
	testing.expect(t, a.cues[0].kind == .Kneel)
	anim_order(&a, 0)
	testing.expect(t, len(a.cues) == 2 && a.cues[0].kind == .Stand)
}
