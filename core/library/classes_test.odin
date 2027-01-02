// SPDX-License-Identifier: MPL-2.0
package library

import "../mesh"
import "../odol"
import "core:os"
import "core:testing"

@(test)
resolve_bases :: proc(t: ^testing.T) {
	idx: Index
	defer destroy(&idx)
	defs := make(Definitions)
	defs["vehicle"] = {
		model = "a3/soft/car.p3d",
	}
	defs["child"] = {
		base = "vehicle",
	}
	defs["self"] = {
		base = "self",
	}
	defer delete(defs)
	resolve_classes(&idx, defs)
	i, ok := model_slot(&idx, "Child")
	testing.expect(t, ok && idx.paths[i] == "a3/soft/car.p3d" && len(idx.paths) == 1)
	_, cycle := model_slot(&idx, "self")
	testing.expect(t, !cycle)
}

@(test)
installed_vehicle_classes :: proc(t: ^testing.T) {
	path := os.get_env("A3WB_TEST_ALTIS", context.temp_allocator)
	if path == "" {return}
	idx := open(path)
	defer destroy(&idx)
	load_classes(&idx)
	for name in ([]string{"B_Soldier_SL_F", "B_MRAP_01_F", "B_Truck_01_transport_F", "B_Truck_01_covered_F", "B_Heli_Light_01_F", "Land_i_House_Big_02_V1_F"}) {
		i, found := model_slot(&idx, name)
		testing.expect(t, found, name)
		if !found {continue}
		data, readable := read_model(&idx, idx.paths[i])
		defer delete(data)
		m, ok := odol.parse(data)
		defer mesh.destroy(&m)
		testing.expect(t, readable && ok && len(m.faces) > 100, name)
	}
}
