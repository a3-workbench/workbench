// SPDX-License-Identifier: MPL-2.0
package library

import "core:strings"

// Installed base-game virtual paths. Keep the EPB camping light separate
// from the original camping furniture archive.
@(private)
prop_models := [?]struct {
	class, path: string,
} {
	{"Land_Cargo20_blue_F", `a3\structures_f\ind\cargo\cargo20_blue_f.p3d`},
	{"Land_Cargo20_military_green_F", `a3\structures_f\ind\cargo\cargo20_military_green_f.p3d`},
	{"Land_Cargo40_grey_F", `a3\structures_f\ind\cargo\cargo40_grey_f.p3d`},
	{"Land_CargoBox_V1_F", `a3\structures_f\ind\cargo\cargobox_v1_f.p3d`},
	{"Land_Cargo_House_V1_F", `a3\structures_f\mil\cargo\cargo_house_v1_f.p3d`},
	{"Land_Cargo_HQ_V1_F", `a3\structures_f\mil\cargo\cargo_hq_v1_f.p3d`},
	{"Land_Cargo_Tower_V1_F", `a3\structures_f\mil\cargo\cargo_tower_v1_f.p3d`},
	{"Land_Cargo_Patrol_V1_F", `a3\structures_f\mil\cargo\cargo_patrol_v1_f.p3d`},
	{"Land_BarGate_F", `a3\structures_f\walls\bargate_f.p3d`},
	{"Land_BagFence_Long_F", `a3\structures_f\mil\bagfence\bagfence_long_f.p3d`},
	{"Land_BagFence_Corner_F", `a3\structures_f\mil\bagfence\bagfence_corner_f.p3d`},
	{"Land_BagFence_End_F", `a3\structures_f\mil\bagfence\bagfence_end_f.p3d`},
	{"Land_BarrelWater_F", `a3\structures_f\items\vessels\barrelwater_f.p3d`},
	{"Land_BarrelEmpty_F", `a3\structures_f\items\vessels\barrelempty_f.p3d`},
	{"Land_CanisterFuel_F", `a3\structures_f\items\vessels\canisterfuel_f.p3d`},
	{"Land_Camping_Light_F", `a3\structures_f_epb\civ\camping\camping_light_f.p3d`},
	{"Land_CampingChair_V1_F", `a3\structures_f\civ\camping\campingchair_v1_f.p3d`},
	{"Land_CampingTable_F", `a3\structures_f\civ\camping\campingtable_f.p3d`},
}

// Returned strings are static. Unknown classes and triggers have no model.
prop_path :: proc(class: string) -> string {
	if len(class) < 6 || len(class) > 64 || !strings.equal_fold(class[:5], "land_") {return ""}
	for model in prop_models {
		if strings.equal_fold(class, model.class) {return model.path}
	}
	return ""
}
