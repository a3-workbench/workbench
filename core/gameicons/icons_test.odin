// SPDX-License-Identifier: MPL-2.0
package gameicons

import "core:testing"

@(test)
editor_paths :: proc(t: ^testing.T) {
	testing.expect_value(
		t,
		resolve("Object", "Flag_NATO_F", false, false),
		Icon{MAP + "markers/flags/nato_ca.paa", true},
	)
	testing.expect_value(
		t,
		resolve("Marker", "flag_NATO", false, false),
		resolve("Object", "Flag_NATO_F", false, false),
	)
	testing.expect_value(
		t,
		resolve("Marker", "MIL_warning", false, false).path,
		MAP + "markers/military/warning_ca.paa",
	)
	testing.expect_value(
		t,
		resolve("Marker", "B_inf", false, false).path,
		MAP + "markers/nato/b_inf.paa",
	)
	testing.expect_value(
		t,
		resolve("Object", "B_medic_F", false, true).path,
		MAP + "vehicleicons/iconmanmedic_ca.paa",
	)
	testing.expect_value(
		t,
		resolve("Object", "B_medic_F", true, true).path,
		EDEN + "cfg3den/object/iconplayer_ca.paa",
	)
	for value in ([]string{"mil_../../flag", "hd_\\", "flag_%s", "N_..", "unrecognized"}) {
		testing.expect_value(t, resolve("Marker", value, false, false), Icon{})
	}
}
