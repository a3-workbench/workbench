// SPDX-License-Identifier: MPL-2.0
package main

import "core:testing"

// Pure argument construction only. No process creation or Steam calls.
@(test)
launch_arguments :: proc(t: ^testing.T) {
	option := game_option("/tmp/Two Words.Altis/mission.sqm", false, true)
	testing.expect_value(t, option, `Z:\tmp\Two Words.Altis\mission.sqm`)
	args := launch_args("/usr/bin/steam", option, true, false)
	testing.expect(
		t,
		len(args) == 6 && args[1] == "-applaunch" && args[2] == "107410" && args[5] == option,
	)
	mod_arg := game_option("C:/Workshop/Mod/.hemttout/build", true, false)
	testing.expect_value(t, mod_arg, `-mod=C:\Workshop\Mod\.hemttout\build`)
	testing.expect_value(
		t,
		scenario_option("Island.Altis"),
		`-init=playMission["","Island.Altis"]`,
	)
	for name in ([]string{"..", "A\".Altis", "name;something.VR", "a/b.VR", "../bad.Altis", "a"}) {
		testing.expect(t, scenario_option(name) == "")
	}
	testing.expect(t, game_option("/tmp/a;b", true, true) == "")
}
