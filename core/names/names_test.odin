// SPDX-License-Identifier: MPL-2.0
package names

import "core:testing"

@(test)
labels :: proc(t: ^testing.T) {
	table: Table
	defer destroy(&table)
	parse(
		&table,
		`<Key ID="STR_A3_CfgVehicles_Example_F0"><Original>Base</Original><English>Example</English></Key>
<Key ID="str_a3_c_cfgvehicles_vehicle_f0"><Original>Vehicle</Original></Key>
<Key ID="str_a3_Man_F0"><Original>Man</Original></Key>
<Key ID="str_a3_man_f0"><Original>Duplicate</Original></Key>
<Key ID="str_a3_other_f0"><Original>&external;</Original></Key>
<Key ID="str_a3_bad_f0"><Original>Truncated`,
	)
	testing.expect(t, len(table) == 3)
	testing.expect(t, table["example_f"] == "Example")
	testing.expect(t, table["vehicle_f"] == "Vehicle")
	testing.expect(t, table["man_f"] == "Man")
}
