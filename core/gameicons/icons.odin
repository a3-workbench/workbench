// SPDX-License-Identifier: MPL-2.0
package gameicons

import "core:fmt"
import "core:strings"

MAP :: "a3/ui_f/data/map/"
EDEN :: "a3/3den/data/"

Icon :: struct {
	path:       string,
	full_color: bool,
}

// Resolve only installed UI resources. Reject separators before interpolating
// names from a mission. Returned paths may borrow the temporary allocator.
resolve :: proc(kind, class: string, player, character: bool) -> Icon {
	if len(class) > 160 {return {}}
	for c in class {
		if !(c >= 'a' && c <= 'z' ||
			   c >= 'A' && c <= 'Z' ||
			   c >= '0' && c <= '9' ||
			   c == '_') {return {}}
	}
	name := strings.to_lower(class, context.temp_allocator)
	switch kind {
	case "Trigger":
		return {path = EDEN + "displays/display3den/panelright/modetriggers_ca.paa"}
	case "Marker":
		return marker(name)
	case "Waypoint":
		switch name {
		case "", "move":
			name = "move"
		case "sad":
			name = "seekanddestroy"
		case "cycle",
		     "destroy",
		     "dismiss",
		     "follow",
		     "getin",
		     "getinnearest",
		     "getout",
		     "guard",
		     "hold",
		     "hook",
		     "join",
		     "leader",
		     "load",
		     "loiter",
		     "scripted",
		     "unload",
		     "unhook":
		case:
			return {path = MAP + "mapcontrol/waypointeditor_ca.paa"}
		}
		return {path = fmt.tprintf(EDEN + "cfgwaypoints/%s_ca.paa", name)}
	case "Object":
		if player {return {path = EDEN + "cfg3den/object/iconplayer_ca.paa"}}
		if strings.has_prefix(name, "flag_") && strings.has_suffix(name, "_f") && len(name) > 7 {
			return flag(name[5:len(name) - 2])
		}
		glyph := vehicle(name, character)
		if glyph != "" {return {path = fmt.tprintf(MAP + "vehicleicons/icon%s_ca.paa", glyph)}}
	}
	return {}
}

flag :: proc(name: string) -> Icon {
	name := name
	switch name {
	case "us":
		name = "usa"
	case "gb":
		name = "uk"
	case "indep":
		name = "aaf"
	case "syndikat":
		name = "syndicat"
	}
	return {path = fmt.tprintf(MAP + "markers/flags/%s_ca.paa", name), full_color = true}
}

marker :: proc(name: string) -> Icon {
	if name == "ellipse" ||
	   name ==
		   "rectangle" {return {path = fmt.tprintf(EDEN + "cfg3den/marker/icon%s_ca.paa", name)}}
	if strings.has_prefix(name, "flag_") {return flag(name[5:])}
	if strings.has_prefix(
		name,
		"mil_",
	) {return {path = fmt.tprintf(MAP + "markers/military/%s_ca.paa", name[4:])}}
	if strings.has_prefix(
		name,
		"hd_",
	) {return {path = fmt.tprintf(MAP + "markers/handdrawn/%s_ca.paa", name[3:])}}
	if strings.has_prefix(
		name,
		"respawn_",
	) {return {path = fmt.tprintf(MAP + "markers/nato/%s_ca.paa", name)}}
	if strings.has_prefix(
		name,
		"loc_",
	) {return {path = fmt.tprintf(MAP + "mapcontrol/%s_ca.paa", name[4:])}}
	if len(name) > 2 && name[1] == '_' && strings.contains("bnoc", name[:1]) {
		return {path = fmt.tprintf(MAP + "markers/nato/%s.paa", name)}
	}
	return {}
}

vehicle :: proc(name: string, character: bool) -> string {
	if character {
		if strings.contains(name, "medic") {return "manmedic"}
		if strings.contains(name, "engineer") {return "manengineer"}
		if strings.contains(name, "recon") {return "manrecon"}
		if strings.contains(name, "_ar_") {return "manmg"}
		if strings.contains(name, "_at_") {return "manat"}
		if strings.contains(name, "_sl_") || strings.contains(name, "_tl_") {return "manleader"}
		return "man"
	}
	if strings.has_prefix(name, "box_") || strings.contains(name, "ammobox") {return "crate"}
	for pair in ([][2]string{{"_heli_", "helicopter"}, {"_plane_", "plane"}, {"_boat_", "ship"}, {"_truck_", "truck"}, {"_mbt_", "tank"}, {"_apc_", "apc"}, {"_mrap_", "car"}, {"_offroad_", "car"}, {"_hatchback_", "car"}, {"_suv_", "car"}, {"_quadbike_", "motorcycle"}, {"_lsv_", "car"}, {"_mortar_", "staticmortar"}}) {
		if strings.contains(name, pair[0]) {return pair[1]}
	}
	return ""
}
